"""ERD·요구사항에 있던 기능: 즐겨찾기, 로그인 잠금, 학번 중복 금지, 40분 완료·중단 판정."""
import re
from datetime import timedelta

import pytest
from conftest import PASSWORD, login, report, telemetry
from sqlalchemy import func, inspect, select
from sqlalchemy.exc import IntegrityError

from models.devices import Devices
from models.favorite import Favorite
from models.state import State
from models.state_log import State_log
from models.users import Users
from services.common import iso, utcnow


def fail_login(client, email="user@example.com"):
    return client.post("/api/v1/users/login", json={"email": email, "password": "wrong-password"})


# ---------------------------------------------------------------- 즐겨찾기 (Favorite)

def test_favorites_require_login(client, device):
    assert client.get("/api/v1/favorites").status_code == 401
    assert client.post("/api/v1/favorites", json={"device_id": "dryer-01"}).status_code == 401
    assert client.post("/api/v1/faverite", json={"device_id": "dryer-01"}).status_code == 401
    assert client.delete("/api/v1/favorites/dryer-01").status_code == 401


def test_favorite_add_list_duplicate_and_delete(client, device, users, db):
    db.add(Devices(device_id="dryer-02", device_name="2번 건조기"))
    db.commit()
    login(client)
    assert client.get("/api/v1/favorites").json() == []

    assert client.post("/api/v1/favorites", json={"device_id": "dryer-02"}).json() == {
        "success": True, "message": "즐겨찾기 추가 완료"}
    # Notion 명세의 경로(/faverite)도 같은 동작을 한다.
    assert client.post("/api/v1/faverite", json={"device_id": "dryer-01"}).json()["success"] is True
    duplicate = client.post("/api/v1/favorites", json={"device_id": "dryer-01"})
    assert duplicate.status_code == 200 and duplicate.json()["success"] is False

    items = client.get("/api/v1/favorites").json()
    assert [item["device_id"] for item in items] == ["dryer-01", "dryer-02"]
    assert {"state", "available", "device_name"} <= items[0].keys()

    assert client.delete("/api/v1/favorites/dryer-01").json() == {"success": True, "message": "즐겨찾기 삭제 완료"}
    assert client.delete("/api/v1/favorites/dryer-01").json()["success"] is False
    assert [item["device_id"] for item in client.get("/api/v1/favorites").json()] == ["dryer-02"]


def test_favorite_unknown_device_and_invalid_body(client, device, users):
    login(client)
    assert client.post("/api/v1/favorites", json={"device_id": "missing"}).status_code == 404
    assert client.post("/api/v1/favorites", json={"device_id": " "}).status_code == 422
    assert client.post("/api/v1/favorites", json={}).status_code == 422


def test_favorites_are_private_per_user(client, device, users):
    login(client)
    client.post("/api/v1/favorites", json={"device_id": "dryer-01"})
    client.cookies.clear()
    login(client, users[1].email)
    assert client.get("/api/v1/favorites").json() == []
    assert client.delete("/api/v1/favorites/dryer-01").json()["success"] is False
    assert client.post("/api/v1/favorites", json={"device_id": "dryer-01"}).json()["success"] is True


def test_favorite_does_not_need_running_dryer_or_block_others(client, device, users, db):
    # 구독과 달리 즐겨찾기는 건조기 상태와 무관하고, 여러 사용자가 같은 건조기를 즐겨찾기할 수 있다.
    for user in users[:2]:
        client.cookies.clear()
        login(client, user.email)
        assert client.post("/api/v1/favorites", json={"device_id": "dryer-01"}).json()["success"] is True
    assert db.scalar(select(func.count()).select_from(Favorite)) == 2


def test_account_deletion_removes_favorites(client, device, users, db):
    login(client)
    client.post("/api/v1/favorites", json={"device_id": "dryer-01"})
    assert client.request("DELETE", "/api/v1/users/me", json={"password": PASSWORD}).status_code == 200
    assert db.scalar(select(func.count()).select_from(Favorite)) == 0
    assert db.get(Devices, "dryer-01") is not None


def test_favorite_schema_matches_erd(db):
    inspector = inspect(db.connection())
    assert inspector.get_pk_constraint("favorite")["constrained_columns"] == ["device_id", "user_id"]
    targets = {fk["referred_table"] for fk in inspector.get_foreign_keys("favorite")}
    assert targets == {"devices", "users"}
    db.add(Favorite(device_id="missing", user_id=b"\0" * 16))
    with pytest.raises(IntegrityError):
        db.commit()


# ---------------------------------------------------------------- 로그인 잠금

def test_ten_failures_lock_login_for_ten_minutes(client, users, db):
    for _ in range(9):
        assert fail_login(client).status_code == 401
    locked = fail_login(client)
    assert locked.status_code == 429
    assert "10분 후" in locked.json()["detail"]
    assert int(locked.headers["Retry-After"]) == 600
    # 잠긴 동안에는 올바른 비밀번호도 거부한다.
    correct = client.post("/api/v1/users/login", json={"email": "user@example.com", "password": PASSWORD})
    assert correct.status_code == 429
    assert "session_id" not in correct.cookies
    # 다른 계정은 영향을 받지 않는다.
    login(client, users[1].email)


def test_lock_expires_and_counter_restarts(client, users, db):
    for _ in range(10):
        fail_login(client)
    user = db.get(Users, users[0].user_id)
    user.locked_until = utcnow() - timedelta(seconds=1)
    db.commit()
    # 잠금이 끝나면 다시 처음부터 센다: 한 번 틀려도 곧바로 잠기지 않는다.
    assert fail_login(client).status_code == 401
    db.refresh(user)
    assert user.failed_login_count == 1 and user.locked_until is None
    login(client)


def test_remaining_lock_time_is_reported(client, users, db):
    user = db.get(Users, users[0].user_id)
    user.locked_until = utcnow() + timedelta(minutes=3, seconds=10)
    db.commit()
    response = fail_login(client)
    assert response.status_code == 429
    assert "4분 후" in response.json()["detail"]
    assert 180 < int(response.headers["Retry-After"]) <= 190


def test_unknown_email_never_locks(client, users):
    for _ in range(12):
        assert fail_login(client, "nobody@example.com").status_code == 401


def test_password_reset_unlocks_login(client, users, db, fake_smtp):
    for _ in range(10):
        fail_login(client)
    body = {"email": users[0].email, "name": users[0].name, "number": users[0].number}
    assert client.post("/api/v1/forget/password", json=body).json()["success"] is True
    code = re.search(r"[0-9]{6}", fake_smtp[-1].get_body(("plain",)).get_content()).group()
    check = client.post("/api/v1/forget/check/email_code", json={"email": users[0].email, "code": code})
    assert check.json()["success"] is True
    new_password = "Another-Password-456!"
    assert client.post("/api/v1/change/password", json={"password": new_password}).json()["success"] is True
    response = client.post("/api/v1/users/login", json={"email": users[0].email, "password": new_password})
    assert response.status_code == 200


def test_lock_limits_are_configurable(client, users, monkeypatch):
    monkeypatch.setenv("LOGIN_FAILURE_LIMIT", "3")
    monkeypatch.setenv("LOGIN_LOCK_MINUTES", "1")
    assert fail_login(client).status_code == 401
    assert fail_login(client).status_code == 401
    response = fail_login(client)
    assert response.status_code == 429 and response.headers["Retry-After"] == "60"


# ---------------------------------------------------------------- 학번 중복 금지

def verified_signup(client, fake_smtp, email, number):
    client.post("/api/v1/signup/email", json={"email": email})
    code = re.search(r"[0-9]{6}", fake_smtp[-1].get_body(("plain",)).get_content()).group()
    client.post("/api/v1/check/email_code", json={"email": email, "code": code})
    return client.post("/api/v1/users/signup",
                       json={"email": email, "password": PASSWORD, "name": "새사용자", "number": number,
                             "gender": "female"})


def test_signup_rejects_taken_student_number(client, users, db, fake_smtp):
    response = verified_signup(client, fake_smtp, "dup@example.com", users[0].number)
    assert response.status_code == 409
    assert response.json()["detail"] == "이미 등록된 학번입니다."
    assert db.scalar(select(Users).where(Users.email == "dup@example.com")) is None
    assert verified_signup(client, fake_smtp, "dup@example.com", "9999").status_code == 200


def test_profile_cannot_take_another_users_student_number(client, users):
    login(client)
    response = client.patch("/api/v1/users/me", json={"number": users[1].number})
    assert response.status_code == 409
    assert client.get("/api/v1/users/me").json()["number"] == users[0].number
    # 자기 학번을 그대로 보내는 것은 허용한다.
    assert client.patch("/api/v1/users/me", json={"number": users[0].number}).status_code == 200


def test_student_number_unique_in_database(db, users):
    db.add(Users(email="raw@example.com", password_hash="raw-hash", name="중복", number=users[0].number))
    with pytest.raises(IntegrityError):
        db.commit()


# ---------------------------------------------------------------- 40분 완료·중단 판정

def run(client, start, minutes, end="not_used"):
    assert report(client, telemetry("used", measured_at=iso(start))).status_code == 200
    response = report(client, telemetry(end, measured_at=iso(start + timedelta(minutes=minutes))))
    assert response.status_code == 200
    return response.json()["data"]["state"]


def test_short_run_is_stopped_long_run_is_completed(client, device):
    now = utcnow()
    assert run(client, now - timedelta(hours=3), 39) == "stopped"
    assert run(client, now - timedelta(hours=2), 41) == "completed"


def test_pause_inside_run_keeps_original_start(client, device):
    start = utcnow() - timedelta(hours=1)
    report(client, telemetry("used", measured_at=iso(start)))
    report(client, telemetry("paused", measured_at=iso(start + timedelta(minutes=20))))
    report(client, telemetry("used", measured_at=iso(start + timedelta(minutes=25))))
    end = report(client, telemetry("not_used", measured_at=iso(start + timedelta(minutes=45))))
    assert end.json()["data"]["state"] == "completed"


def test_judged_result_persists_until_next_run(client, device, db):
    start = utcnow() - timedelta(hours=1)
    assert run(client, start, 45) == "completed"
    later = start + timedelta(minutes=50)
    response = report(client, telemetry("not_used", measured_at=iso(later)))
    assert response.json()["data"]["state"] == "completed"
    assert client.get("/api/v1/devices/dryer-01").json()["state"] == "completed"
    # 다음 가동이 시작되면 새로 판정한다.
    assert run(client, start + timedelta(minutes=55), 2) == "stopped"
    states = db.scalars(select(State_log.state).where(State_log.device_id == "dryer-01")
                        .order_by(State_log.created_at)).all()
    assert states == ["used", "completed", "used", "stopped"]


def test_admin_maintenance_log_does_not_reset_run_start(client, device, users):
    start = utcnow() - timedelta(hours=1)
    report(client, telemetry("used", measured_at=iso(start)))
    login(client, "admin@example.com")
    url = "/api/v1/admin/devices/dryer-01/availability"
    assert client.patch(url, json={"unavailable": True, "reason": "점검"}).status_code == 200
    assert client.patch(url, json={"unavailable": False}).status_code == 200
    end = report(client, telemetry("not_used", measured_at=iso(start + timedelta(minutes=45))))
    assert end.json()["data"]["state"] == "completed"


def test_error_state_is_not_judged(client, device):
    start = utcnow() - timedelta(hours=1)
    report(client, telemetry("used", measured_at=iso(start)))
    response = report(client, telemetry("error", sensor_error="센서 오류", measured_at=iso(start + timedelta(minutes=5))))
    assert response.json()["data"]["state"] == "error"
    after_error = report(client, telemetry("not_used", measured_at=iso(start + timedelta(minutes=6))))
    assert after_error.json()["data"]["state"] == "not_used"


def test_idle_device_reports_stay_as_sent(client, device, db):
    # 가동한 적 없는 장치가 보내는 상태는 그대로 저장한다.
    assert report(client, telemetry("not_used")).json()["data"]["state"] == "not_used"
    assert db.scalar(select(func.count()).select_from(State_log)) == 0


def test_run_threshold_is_configurable(client, device, monkeypatch):
    monkeypatch.setenv("RUN_COMPLETE_MINUTES", "10")
    assert run(client, utcnow() - timedelta(hours=1), 11) == "completed"


def test_run_without_start_log_keeps_reported_state(client, device, db):
    # 로그 없이 'used'로 들어 있는 기존 데이터: 시작 시각을 모르면 장치 값을 따른다.
    row = db.get(State, "dryer-01")
    row.state = "used"
    db.commit()
    assert report(client, telemetry("not_used")).json()["data"]["state"] == "not_used"
