import pytest
from sqlalchemy import func, inspect, select
from sqlalchemy.exc import IntegrityError, OperationalError

from conftest import PASSWORD, login, report, telemetry
from database.connection import Create_db
from main import app
from models.inquiry import Inquiry
from models.session_model import Session_Model
from models.state import State
from models.users import Users
from services.common import utcnow


def test_notice_crud_pinning_and_admin_authorization(client, users):
    data = {"title": "점검 공지", "content": "점검합니다.", "pinned": False}
    assert client.post("/api/v1/admin/notices", json=data).status_code == 401
    login(client)
    assert client.post("/api/v1/admin/notices", json=data).status_code == 403
    client.cookies.clear()
    login(client, "admin@example.com")
    first = client.post("/api/v1/admin/notices", json=data).json()
    pinned = client.post("/api/v1/admin/notices", json={**data, "title": "중요", "pinned": True}).json()
    assert client.get("/api/v1/notices").json()[0]["id"] == pinned["id"]
    url = "/api/v1/admin/notices/" + first["id"]
    assert client.patch(url, json={"content": "수정되었습니다."}).json()["content"] == "수정되었습니다."
    assert client.get("/api/v1/notices/" + first["id"]).status_code == 200
    assert client.post("/api/v1/admin/notices", json={**data, "title": " "}).status_code == 422
    assert client.delete(url).json()["success"] is True
    assert client.get("/api/v1/notices/" + first["id"]).status_code == 404


def test_home_shows_only_pinned_notices_and_admin_can_toggle_pin(client, users):
    """홈 화면은 ?pinned=true로 고정 공지만 받고, 관리자는 PATCH로 고정을 켜고 끈다."""
    login(client, "admin@example.com")
    plain = client.post("/api/v1/admin/notices",
                        json={"title": "일반", "content": "본문", "pinned": False}).json()
    pinned = client.post("/api/v1/admin/notices",
                         json={"title": "홈 공지", "content": "본문", "pinned": True}).json()
    client.cookies.clear()
    login(client)
    titles = lambda url: [item["title"] for item in client.get(url).json()]
    assert titles("/api/v1/notices?pinned=true") == ["홈 공지"]
    assert titles("/api/v1/notices?pinned=false") == ["일반"]
    assert titles("/api/v1/notices") == ["홈 공지", "일반"]
    client.cookies.clear()
    login(client, "admin@example.com")
    assert client.patch("/api/v1/admin/notices/" + plain["id"], json={"pinned": True}).json()["pinned"] is True
    assert client.patch("/api/v1/admin/notices/" + pinned["id"], json={"pinned": False}).json()["pinned"] is False
    assert titles("/api/v1/notices?pinned=true") == ["일반"]


def test_new_notice_is_pinned_to_home_by_default(client, users):
    login(client, "admin@example.com")
    created = client.post("/api/v1/admin/notices", json={"title": "새 공지", "content": "본문"}).json()
    assert created["pinned"] is True
    assert [n["title"] for n in client.get("/api/v1/notices?pinned=true").json()] == ["새 공지"]


PNG = bytes.fromhex("89504e470d0a1a0a") + bytes(32)


def test_notice_image_upload_view_replace_and_remove(client, users):
    """관리자가 공지에 사진을 올리면 image_url이 생기고, 지우면 다시 None이 된다."""
    login(client, "admin@example.com")
    created = client.post("/api/v1/admin/notices", json={"title": "사진 공지", "content": "본문"}).json()
    assert created["image_url"] is None
    notice_id = created["id"]
    put = client.put(f"/api/v1/admin/notices/{notice_id}/image", content=PNG,
                     headers={"Content-Type": "image/png"})
    assert put.status_code == 200
    url = put.json()["image_url"]
    assert url.startswith(f"/api/v1/notices/{notice_id}/image?v=")
    assert client.get("/api/v1/notices").json()[0]["image_url"] == url
    client.cookies.clear()  # 사진은 공지 목록처럼 로그인 없이도 보인다.
    image = client.get(url)
    assert image.status_code == 200 and image.content == PNG
    assert image.headers["content-type"] == "image/png"
    login(client, "admin@example.com")
    jpeg = bytes.fromhex("ffd8ffe0") + bytes(32)
    replaced = client.put(f"/api/v1/admin/notices/{notice_id}/image", content=jpeg).json()
    assert replaced["image_url"] != url  # 사진이 바뀌면 주소도 바뀐다(캐시 무효화).
    assert client.get(replaced["image_url"]).content == jpeg
    removed = client.delete(f"/api/v1/admin/notices/{notice_id}/image")
    assert removed.json()["image_url"] is None
    assert client.get(f"/api/v1/notices/{notice_id}/image").status_code == 404


def test_notice_image_rejects_non_images_big_files_and_non_admins(client, users):
    login(client, "admin@example.com")
    notice_id = client.post("/api/v1/admin/notices", json={"title": "공지", "content": "본문"}).json()["id"]
    url = f"/api/v1/admin/notices/{notice_id}/image"
    assert client.put(url, content=b"not an image").status_code == 415
    assert client.put(url, content=b"").status_code == 422
    assert client.put(url, content=PNG + bytes(3 * 1024 * 1024)).status_code == 413
    client.cookies.clear()
    login(client)
    assert client.put(url, content=PNG).status_code == 403


def test_inquiry_privacy_admin_filters_and_status(client, device, users):
    login(client)
    data = {"device_id": "dryer-01", "error_type": "센서 오류", "title": "확인 요청", "content": "장치 상태를 확인해 주세요."}
    created = client.post("/api/v1/inquiries", json=data)
    assert created.status_code == 200
    inquiry_id = created.json()["id"]
    assert client.get("/api/v1/inquiries").json()[0]["id"] == inquiry_id
    client.cookies.clear()
    login(client, "second@example.com")
    assert client.get("/api/v1/inquiries").json() == []
    client.cookies.clear()
    login(client, "admin@example.com")
    items = client.get("/api/v1/admin/inquiries?status=unread&device_id=dryer-01").json()
    assert items[0]["reporter"]["name"] == users[0].name
    assert client.get("/api/v1/admin/inquiries/" + inquiry_id).status_code == 200
    assert client.patch("/api/v1/admin/inquiries/" + inquiry_id + "/status", json={"status": "resolved"}).json()["status"] == "resolved"
    assert client.get("/api/v1/admin/inquiries?status=unread").json() == []
    assert client.patch("/api/v1/admin/inquiries/" + inquiry_id + "/status", json={"status": "invalid"}).status_code == 422
    assert client.post("/api/v1/inquiries", json={**data, "device_id": "missing"}).status_code == 404
    without_title = {key: value for key, value in data.items() if key != "title"}
    assert client.post("/api/v1/inquiries", json=without_title).status_code == 200


def test_account_deletion_cleans_references_and_sessions(client, users, device, db):
    login(client)
    user_id = users[0].user_id
    client.post("/api/v1/inquiries", json={"title": "문의", "content": "내용", "error_type": "기타"})
    report(client, telemetry())
    client.post("/api/v1/subscribe/add", json={"device_id": "dryer-01"})
    assert client.request("DELETE", "/api/v1/users/me", json={"password": "wrong"}).status_code == 403
    result = client.request("DELETE", "/api/v1/users/me", json={"password": PASSWORD})
    assert result.status_code == 200
    assert db.get(Users, user_id) is None
    assert db.scalar(select(func.count()).select_from(Session_Model).where(Session_Model.user_id == user_id)) == 0
    assert db.scalar(select(func.count()).select_from(Inquiry).where(Inquiry.user_id == user_id)) == 0
    assert db.get(State, "dryer-01") is not None
    assert client.get("/api/v1/users/me").status_code == 401


def test_foreign_keys_are_enforced(db):
    db.add(State(device_id="missing-device", state="used", updated_at=utcnow()))
    with pytest.raises(IntegrityError):
        db.commit()
    db.rollback()


def test_database_error_is_sanitized(client):
    def failed_db():
        raise OperationalError("SELECT secret", {"password": "do-not-expose"}, Exception("private-error"))
    app.dependency_overrides[Create_db] = failed_db
    response = client.get("/api/v1/state/all")
    assert response.status_code == 503
    assert "secret" not in response.text and "do-not-expose" not in response.text


def test_health_info_and_empty_lists(client):
    assert client.get("/health").json()["status"] == "ok"
    assert client.get("/health").json()["version"]  # 배포 서버는 커밋 번호, 로컬은 dev
    assert client.get("/api/v1/info").json()["poll_interval_seconds"] == 5
    assert client.get("/api/v1/notices").json() == []
    assert client.get("/api/v1/devices").json() == []


def test_profile_updates_only_name_and_student_number(client, users):
    login(client)
    before = client.get("/api/v1/users/me").json()
    assert set(before) == {"user_id", "name", "email", "number", "gender", "is_admin"}
    response = client.patch("/api/v1/users/me", json={"name": "새 이름", "number": "2345"})
    assert response.status_code == 200
    assert response.json()["name"] == "새 이름"
    assert response.json()["number"] == "2345"
    assert client.patch("/api/v1/users/me", json={"number": "123456"}).status_code == 422
    assert client.patch("/api/v1/users/me", json={"image_url": "https://example.com/img.png"}).status_code == 422


def test_removed_features_have_no_routes_or_tables(client, db):
    schema = app.openapi()
    paths = schema["paths"]
    removed_routes = (
        "/devices/{device_id}/door", "/guide", "/admin/login",
        "/devices/{device_id}/events", "/users/me/history", "/users/me/history/{cycle_id}",
        "/users/me/image", "/users/me/settings", "/users/me/push-tokens",
        "/notifications/stream", "/notifications/{notification_id}/read",
    )
    assert all("/api/v1" + path not in paths for path in removed_routes)
    fields = schema["components"]["schemas"]["Device_State"]["properties"]
    assert not {"door_open", "event_id", "progress"} & fields.keys()

    inspector = inspect(db.connection())
    assert set(inspector.get_table_names()) == {
        "users", "session", "devices", "state", "state_log", "subscribe", "subscribe_log", "notice", "inquiry",
        "favorite", "push_token", "notification",
    }
    assert {column["name"] for column in inspector.get_columns("state")} == {
        "device_id", "state", "updated_at", "unavailable", "unavailable_reason", "last_seen_at", "sensor_error",
    }
