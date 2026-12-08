from datetime import timedelta
import json
from pathlib import Path
import re

import pytest
from sqlalchemy import select
from sqlalchemy.exc import OperationalError

from conftest import PASSWORD, login
from main import app
from models.session_model import Session_Model
from models.users import Users
from services.common import utcnow


def code_from(messages):
    return re.search(r"[0-9]{6}", messages[-1].get_body(("plain",)).get_content()).group()


def test_active_notion_contract_is_preserved():
    contract = json.loads((Path(__file__).parents[1] / "docs/notion-api-contract.json").read_text(encoding="utf-8"))
    paths = app.openapi()["paths"]
    assert all(path.startswith("/") for path in paths)
    for endpoint in contract:
        exposed = endpoint["method"].lower() in paths.get(endpoint["path"], {})
        assert exposed is not endpoint.get("retired", False)
    assert paths["/api/v1/users/me"]["get"]["security"] == [{"SessionCookie": []}]
    assert paths["/api/v1/state/{device_id}"]["patch"]["security"] == [{"DeviceKey": []}]


def test_login_completes_within_documented_budget(client, users):
    import time
    started = time.perf_counter()
    login(client)
    assert time.perf_counter() - started < 2.0


def test_signup_verification_and_uuid(client, db, fake_smtp):
    data = {"email": "new@example.com", "password": PASSWORD, "name": "새사용자", "number": "1234", "gender": "male"}
    assert client.post("/api/v1/users/signup", json=data).status_code == 403
    assert client.post("/api/v1/signup/email", json={"email": data["email"]}).json() == {
        "success": True, "message": "메일 발송 성공"}
    code = code_from(fake_smtp)
    check = client.post("/api/v1/check/email_code", json={"email": data["email"], "code": code})
    assert check.json() == {"success": True, "message": "인증 성공", "massage": "인증 성공"}
    # 가입이 학번 중복 등으로 실패해 다시 누르면 같은 번호를 또 확인한다. 이때도 성공이어야 한다.
    assert client.post("/api/v1/check/email_code", json={"email": data["email"], "code": code}).json()["success"] is True
    response = client.post("/api/v1/users/signup", json=data)
    assert response.json() == {"success": True, "message": "회원가입이 완료되었습니다."}
    user = db.scalar(select(Users).where(Users.email == data["email"]))
    assert len(user.user_id) == 16
    assert user.password_hash != PASSWORD
    assert client.post("/api/v1/users/signup", json=data).status_code == 409
    assert client.post("/api/v1/users/login", json={"email": data["email"], "password": PASSWORD}).status_code == 200


def test_signup_can_retry_after_failed_database_commit(client, db, fake_smtp, monkeypatch):
    email = "retry@example.com"
    assert client.post("/api/v1/signup/email", json={"email": email}).status_code == 200
    verification = client.post("/api/v1/check/email_code", json={"email": email, "code": code_from(fake_smtp)})
    assert verification.json()["success"]
    data = {"email": email, "password": PASSWORD, "name": "재시도", "number": "1234", "gender": "male"}

    def fail_commit():
        raise OperationalError(None, None, RuntimeError("temporary database failure"))

    with monkeypatch.context() as mock:
        mock.setattr(db, "commit", fail_commit)
        assert client.post("/api/v1/users/signup", json=data).status_code == 503
    db.rollback()
    assert client.post("/api/v1/users/signup", json=data).status_code == 200


@pytest.mark.parametrize("change", [{"email": "bad"}, {"password": "short"}, {"number": "12345"},
                                    {"name": " "}, {"password_confirm": "different"}])
def test_signup_invalid_input(client, change):
    data = {"email": "new@example.com", "password": PASSWORD, "name": "사용자", "number": "1234", **change}
    assert client.post("/api/v1/users/signup", json=data).status_code == 422


def test_email_failures_throttle_expiry_and_attempt_limit(client, fake_smtp, monkeypatch):
    email = "new@example.com"
    payload = {"email": email}
    monkeypatch.setattr("auth.auth_email.monotonic", lambda: 1_000)
    client.post("/api/v1/signup/email", json=payload)
    assert client.post("/api/v1/signup/email", json=payload).status_code == 429
    code = code_from(fake_smtp)
    wrong = "000000" if code != "000000" else "111111"
    for _ in range(5):
        assert client.post("/api/v1/check/email_code", json={"email": email, "code": wrong}).json()["success"] is False
    assert client.post("/api/v1/check/email_code", json={"email": email, "code": code}).json()["success"] is False
    monkeypatch.setattr("auth.auth_email.monotonic", lambda: 1_301)
    result = client.post("/api/v1/check/email_code", json={"email": email, "code": code})
    assert result.json()["massage"] == "시간 초과"


def test_wrong_code_then_right_code_and_resend_after_30_seconds(client, fake_smtp, monkeypatch):
    """한 번 틀려도 맞는 번호는 통과하고, 30초가 지나면 새 번호를 받을 수 있다."""
    email = "retry-code@example.com"
    now = [1_000]
    monkeypatch.setattr("auth.auth_email.monotonic", lambda: now[0])
    assert client.post("/api/v1/signup/email", json={"email": email}).status_code == 200
    first = code_from(fake_smtp)
    wrong = "000000" if first != "000000" else "111111"
    assert client.post("/api/v1/check/email_code", json={"email": email, "code": wrong}).json()["massage"] == "인증 실패"
    now[0] += 29
    assert client.post("/api/v1/signup/email", json={"email": email}).status_code == 429
    now[0] += 1
    assert client.post("/api/v1/signup/email", json={"email": email}).status_code == 200
    second = code_from(fake_smtp)
    assert client.post("/api/v1/check/email_code", json={"email": email, "code": second}).json()["success"] is True
    data = {"email": email, "password": PASSWORD, "name": "재전송", "number": "1235", "gender": "male"}
    assert client.post("/api/v1/users/signup", json=data).status_code == 200


def test_smtp_failure_is_safe(client, monkeypatch):
    def fail(*args, **kwargs):
        raise OSError("sensitive provider error")
    payload = {"email": "new@example.com"}
    with monkeypatch.context() as smtp:
        smtp.setattr("auth.auth_email.smtplib.SMTP_SSL", fail)
        response = client.post("/api/v1/signup/email", json=payload)
    assert response.status_code == 503
    assert "sensitive" not in response.text
    assert client.post("/api/v1/signup/email", json=payload).status_code == 200


def test_login_session_cookie_logout(client, users, db):
    result = login(client)
    assert result.json() == {"message": "로그인 성공", "is_admin": False, "verification_required": False, "code_email_options": [], "code_sent": False}
    cookie = result.headers["set-cookie"]
    assert "HttpOnly" in cookie and "Max-Age=86400" in cookie and "SameSite=lax" in cookie
    token = client.cookies.get("session_id")
    assert client.get("/api/v1/users/me").json()["email"] == users[0].email
    assert client.post("/api/v1/logout").json() == {"message": "로그아웃되었습니다."}
    assert db.get(Session_Model, token) is None
    assert client.get("/api/v1/users/me").status_code == 401


def test_expired_and_legacy_sessions(client, users, db):
    login(client)
    token = client.cookies.get("session_id")
    client.cookies.clear()
    client.cookies.set("Session_id", token)
    assert client.get("/api/v1/users/me").status_code == 200
    session = db.get(Session_Model, token)
    session.expired_at = utcnow() - timedelta(seconds=1)
    db.commit()
    assert client.get("/api/v1/users/me").status_code == 401
    assert db.get(Session_Model, token) is None


def test_login_accepts_correct_password_below_failure_limit(client, users, db):
    for _ in range(9):
        response = client.post("/api/v1/users/login", json={"email": users[0].email, "password": "bad"})
        assert response.status_code == 401
    login(client)
    db.refresh(users[0])
    assert users[0].failed_login_count == 0 and users[0].locked_until is None


def test_password_change_requires_recent_password_authentication(client, users, db):
    login(client)
    assert client.post("/api/v1/change/password", json={"password": "NewPassword-123"}).status_code == 403
    assert client.post("/api/v1/change/password_auth", json={"password": "bad"}).json()["success"] is False
    assert client.post("/api/v1/change/password_auth", json={"password": PASSWORD}).json()["success"] is True
    assert client.post("/api/v1/change/password", json={"password": "NewPassword-123"}).json()["message"] == "변경 완료"
    assert client.get("/api/v1/users/me").status_code == 401
    assert client.post("/api/v1/users/login", json={"email": users[0].email, "password": PASSWORD}).status_code == 401
    assert client.post("/api/v1/users/login", json={"email": users[0].email, "password": "NewPassword-123"}).status_code == 200


def test_reset_codes_are_scoped_and_single_use(client, users, db, fake_smtp):
    user = users[0]
    client.post("/api/v1/signup/email", json={"email": "signup-only@example.com"})
    code = code_from(fake_smtp)
    assert client.post("/api/v1/forget/check/email_code", json={"email": "signup-only@example.com", "code": code}).json()["success"] is False
    bad = client.post("/api/v1/forget/password", json={"email": user.email, "name": "틀림", "number": user.number})
    assert bad.json()["success"] is False
    assert client.post("/api/v1/forget/password", json={"email": user.email, "name": user.name, "number": user.number}).json()["success"] is True
    code = code_from(fake_smtp)
    assert client.post("/api/v1/forget/check/email_code", json={"email": user.email, "code": code}).json()["success"] is True
    assert client.get("/api/v1/users/me").status_code == 401
    assert client.post("/api/v1/change/password", json={"password": "Recovered-Password"}).status_code == 200
    assert client.post("/api/v1/forget/check/email_code", json={"email": user.email, "code": code}).json()["success"] is False
    assert client.post("/api/v1/users/login", json={"email": user.email, "password": "Recovered-Password"}).status_code == 200


def test_shared_login_returns_role_and_enforces_admin_access(client, users):
    assert client.get("/api/v1/admin/devices").status_code == 401
    assert login(client).json()["is_admin"] is False
    assert client.get("/api/v1/admin/devices").status_code == 403
    assert login(client, users[2].email).json() == {"message": "로그인 성공", "is_admin": True, "verification_required": False, "code_email_options": [], "code_sent": False}
    assert client.get("/api/v1/users/me").json()["is_admin"] is True
    assert client.get("/api/v1/admin/devices").status_code == 200


def test_auto_login_keeps_the_session_for_90_days(client, users, db):
    """자동 로그인(remember)을 켜면 세션과 쿠키가 90일, 끄면 24시간 유지된다."""
    from datetime import timedelta
    from sqlalchemy import select
    from models.session_model import Session_Model
    from services.common import utc, utcnow

    def lifetime(remember):
        response = client.post("/api/v1/users/login",
                               json={"email": users[0].email, "password": PASSWORD, "remember": remember})
        assert response.status_code == 200
        assert f"Max-Age={90 * 86400 if remember else 86400}" in response.headers["set-cookie"]
        token = response.cookies["session_id"]
        row = db.scalar(select(Session_Model).where(Session_Model.session_id == token))
        return utc(row.expired_at) - utcnow()

    assert timedelta(days=89) < lifetime(True) <= timedelta(days=90)
    assert timedelta(hours=23) < lifetime(False) <= timedelta(days=1)


def test_pasted_code_with_spaces_is_accepted(client, users, fake_smtp):
    """메일에서 드래그해 복사한 인증번호에 공백·줄바꿈이 섞여 있어도 통과한다."""
    user = users[0]
    assert client.post("/api/v1/forget/password", json={"email": user.email, "name": user.name, "number": user.number}).json()["success"] is True
    code = code_from(fake_smtp)
    pasted = " " + " ".join(code) + "\n"
    assert client.post("/api/v1/forget/check/email_code", json={"email": user.email, "code": pasted}).json()["success"] is True
