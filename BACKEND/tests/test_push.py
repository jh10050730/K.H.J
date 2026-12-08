"""FCM 푸시 알림: 토큰 등록·해제와 건조 완료·중단 알림."""
import base64
import io
import json
import urllib.error
import urllib.parse
from datetime import timedelta

import pytest
from conftest import PASSWORD, login, report, telemetry
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding, rsa
from sqlalchemy import func, select

from models.notification import Notification
from models.push_token import PushToken
from services import push
from services.common import iso, utcnow

TOKEN_A = "fcm-token-A:" + "a" * 140
TOKEN_B = "fcm-token-B:" + "b" * 140
PRIVATE_KEY = rsa.generate_private_key(public_exponent=65537, key_size=2048)
ACCOUNT = {
    "type": "service_account", "project_id": "khj-test", "client_email": "push@khj-test.iam.gserviceaccount.com",
    "token_uri": "https://oauth2.googleapis.com/token",
    "private_key": PRIVATE_KEY.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8,
                                             serialization.NoEncryption()).decode(),
}


class Response(io.BytesIO):
    def __enter__(self):
        return self

    def __exit__(self, *args):
        self.close()


def unb64(text):
    return base64.urlsafe_b64decode(text + "=" * (-len(text) % 4))


class _SharedSession:
    """알림 작업이 테스트 트랜잭션을 그대로 쓰게 한다(close는 무시)."""
    def __init__(self, db):
        self.db = db

    def __getattr__(self, name):
        return getattr(self.db, name)

    def close(self):
        pass


@pytest.fixture
def fcm(monkeypatch, db):
    """FCM과 Google OAuth를 흉내 낸다. sent에 보낸 메시지, failures에 토큰별 오류 코드를 넣는다."""
    sent, failures, oauth = [], {}, []

    def urlopen(request, timeout=None):
        if request.full_url == ACCOUNT["token_uri"]:
            form = urllib.parse.parse_qs(request.data.decode())
            oauth.append(form["assertion"][0])
            return Response(json.dumps({"access_token": "oauth-access", "expires_in": 3600}).encode())
        assert request.full_url == "https://fcm.googleapis.com/v1/projects/khj-test/messages:send"
        assert request.get_header("Authorization") == "Bearer oauth-access"
        message = json.loads(request.data)["message"]
        if message["token"] in failures:
            code, body = failures[message["token"]]
            raise urllib.error.HTTPError(request.full_url, code, "error", {}, io.BytesIO(json.dumps(body).encode()))
        sent.append(message)
        return Response(b"{}")

    monkeypatch.setenv("FCM_SERVICE_ACCOUNT_JSON", json.dumps(ACCOUNT))
    monkeypatch.setattr(push, "_cached_token", None)
    monkeypatch.setattr("services.push.urllib.request.urlopen", urlopen)
    monkeypatch.setattr(push, "open_session", lambda: _SharedSession(db))
    return sent, failures, oauth


def register(client, token, platform="android"):
    return client.post("/api/v1/push-tokens", json={"token": token, "platform": platform})


def finish_run(client, users, minutes=50, reported="not_used"):
    """user[0]이 건조기를 선택한 상태에서 가동을 끝낸다."""
    now = utcnow()
    assert report(client, telemetry(measured_at=iso(now - timedelta(minutes=minutes)))).status_code == 200
    login(client)
    assert client.post("/api/v1/subscribe/add", json={"device_id": "dryer-01"}).json()["success"] is True
    response = report(client, telemetry(reported, measured_at=iso(now)))
    assert response.status_code == 200
    return response.json()["data"]["state"]


def test_register_requires_login_and_validates_token(client, users):
    assert register(client, TOKEN_A).status_code == 401
    login(client)
    assert register(client, "short").status_code == 422
    assert register(client, "bad token with spaces " + "x" * 30).status_code == 422
    assert register(client, TOKEN_A, platform="windows").status_code == 422
    assert register(client, TOKEN_A).json() == {"success": True, "message": "푸시 알림 토큰 등록 완료"}
    assert register(client, TOKEN_A, platform=None).status_code == 200  # 같은 토큰을 다시 보내도 된다.


def test_token_moves_to_the_last_logged_in_account_and_is_capped(client, users, db):
    login(client)
    assert register(client, TOKEN_A).status_code == 200
    client.cookies.clear()
    login(client, users[1].email)
    assert register(client, TOKEN_A).status_code == 200
    assert db.get(PushToken, TOKEN_A).user_id == users[1].user_id
    for index in range(12):
        assert register(client, f"device-{index:02d}:" + "c" * 40).status_code == 200
    count = db.scalar(select(func.count()).select_from(PushToken).where(PushToken.user_id == users[1].user_id))
    assert count == 10


def test_remove_only_own_token_and_account_deletion_cleans_up(client, users, db):
    login(client)
    assert register(client, TOKEN_A).status_code == 200
    client.cookies.clear()
    login(client, users[1].email)
    assert client.request("DELETE", "/api/v1/push-tokens", json={"token": TOKEN_A}).status_code == 200
    assert db.get(PushToken, TOKEN_A) is not None  # 남의 토큰은 지우지 못한다.
    client.cookies.clear()
    login(client)
    assert client.request("DELETE", "/api/v1/push-tokens", json={"token": TOKEN_A}).status_code == 200
    assert db.get(PushToken, TOKEN_A) is None

    assert register(client, TOKEN_B).status_code == 200
    assert client.request("DELETE", "/api/v1/users/me", json={"password": PASSWORD}).status_code == 200
    assert db.get(PushToken, TOKEN_B) is None

@pytest.mark.parametrize("minutes, end_state, title", [(50, "completed", "1번 건조기 건조가 끝났어요"), (10, "stopped", "1번 건조기 작동이 멈췄어요")])
def test_run_end_notifies_the_subscriber_on_every_device(client, device, users, fcm, minutes, end_state, title):
    sent, _, oauth = fcm
    login(client)
    assert register(client, TOKEN_A).status_code == 200
    assert register(client, TOKEN_B, platform="ios").status_code == 200
    client.cookies.clear()
    login(client, users[1].email)
    assert register(client, "other-user:" + "d" * 40).status_code == 200  # 선택하지 않은 사용자
    client.cookies.clear()

    assert finish_run(client, users, minutes=minutes) == end_state
    assert sorted(message["token"] for message in sent) == sorted([TOKEN_A, TOKEN_B])
    message = sent[0]
    assert message["notification"]["title"] == title
    history_id = client.get("/api/v1/notifications").json()[0]["id"]  # finish_run이 users[0]으로 로그인해 둠
    assert all(item["data"] == {"type": "run_end", "device_id": "dryer-01", "state": end_state,
                                "notification_id": history_id} for item in sent)

    # OAuth JWT는 서비스 계정 키로 서명되고, 액세스 토큰은 재사용한다.
    assert len(oauth) == 1
    header, claims, signature = oauth[0].split(".")
    PRIVATE_KEY.public_key().verify(unb64(signature), f"{header}.{claims}".encode(), padding.PKCS1v15(),
                                    hashes.SHA256())
    claims = json.loads(unb64(claims))
    assert claims["iss"] == ACCOUNT["client_email"] and claims["aud"] == ACCOUNT["token_uri"]
    assert claims["scope"] == "https://www.googleapis.com/auth/firebase.messaging"


def test_no_push_while_running_or_without_subscribers(client, device, users, fcm):
    sent, _, _ = fcm
    login(client)
    assert register(client, TOKEN_A).status_code == 200
    assert report(client, telemetry("used")).status_code == 200
    assert report(client, telemetry("paused")).status_code == 200
    assert report(client, telemetry("not_used")).status_code == 200  # 선택한 사람이 없음
    assert sent == []


def test_unregistered_tokens_are_removed_and_other_errors_do_not_break_reports(client, device, users, fcm, db):
    sent, failures, _ = fcm
    login(client)
    for token in (TOKEN_A, TOKEN_B, "server-error:" + "e" * 40):
        assert register(client, token).status_code == 200
    client.cookies.clear()
    failures[TOKEN_A] = (404, {"error": {"status": "NOT_FOUND"}})
    failures[TOKEN_B] = (400, {"error": {"status": "INVALID_ARGUMENT",
                                         "details": [{"errorCode": "UNREGISTERED"}]}})
    failures["server-error:" + "e" * 40] = (503, {"error": {"status": "UNAVAILABLE"}})

    assert finish_run(client, users) == "completed"
    assert sent == []
    assert db.get(PushToken, TOKEN_A) is None and db.get(PushToken, TOKEN_B) is None
    assert db.get(PushToken, "server-error:" + "e" * 40) is not None  # 일시 오류는 토큰을 지우지 않는다.


def test_push_is_off_without_service_account(client, device, users, fcm, monkeypatch):
    sent, _, oauth = fcm
    monkeypatch.delenv("FCM_SERVICE_ACCOUNT_JSON")
    login(client)
    assert register(client, TOKEN_A).status_code == 200
    client.cookies.clear()
    assert finish_run(client, users) == "completed"
    assert sent == [] and oauth == []


@pytest.mark.parametrize("raw", ["not json", json.dumps({"project_id": "x"})])
def test_broken_service_account_disables_push(monkeypatch, raw):
    monkeypatch.setenv("FCM_SERVICE_ACCOUNT_JSON", raw)
    assert push.service_account() is None


def test_my_subscriptions_list_until_the_run_ends(client, device, users):
    assert client.get("/api/v1/subscribe/list").status_code == 401
    assert report(client, telemetry("used")).status_code == 200
    login(client)
    assert client.get("/api/v1/subscribe/list").json() == []
    assert client.post("/api/v1/subscribe/add", json={"device_id": "dryer-01"}).json()["success"] is True
    listed = client.get("/api/v1/subscribe/list").json()
    assert [item["device_id"] for item in listed] == ["dryer-01"] and listed[0]["subscriber_count"] == 1
    client.cookies.clear()
    login(client, users[1].email)
    assert client.get("/api/v1/subscribe/list").json() == []  # 남의 구독은 보이지 않는다.
    assert report(client, telemetry("not_used")).status_code == 200  # 가동 종료 → 선택이 풀림
    client.cookies.clear()
    login(client)
    assert client.get("/api/v1/subscribe/list").json() == []


@pytest.mark.parametrize("minutes, end_state, title", [(50, "completed", "1번 건조기 건조가 끝났어요"), (10, "stopped", "1번 건조기 작동이 멈췄어요")])
def test_run_end_is_kept_in_notification_history_even_without_push(client, device, users, db, monkeypatch,
                                                                     minutes, end_state, title):
    monkeypatch.delenv("FCM_SERVICE_ACCOUNT_JSON", raising=False)
    assert client.get("/api/v1/notifications").status_code == 401
    assert finish_run(client, users, minutes=minutes) == end_state
    history = client.get("/api/v1/notifications").json()
    assert len(history) == 1
    item = history[0]
    assert item["type"] == "run_end" and item["device_id"] == "dryer-01" and item["state"] == end_state
    assert item["title"] == title and item["body"] and item["created_at"].endswith("Z")
    assert item["read"] is False
    assert client.get("/api/v1/notifications", params={"limit": 0}).status_code == 422
    assert client.get("/api/v1/notifications", params={"limit": 101}).status_code == 422

    client.cookies.clear()
    login(client, users[1].email)
    assert client.get("/api/v1/notifications").json() == []  # 선택하지 않은 사용자에게는 없다.
    client.cookies.clear()
    login(client)
    assert client.request("DELETE", "/api/v1/users/me", json={"password": PASSWORD}).status_code == 200
    assert db.scalar(select(func.count()).select_from(Notification)) == 0


def test_notification_history_is_newest_first_and_limited(client, device, users):
    finish_run(client, users, minutes=50)
    client.cookies.clear()
    now = utcnow()
    assert report(client, telemetry(measured_at=iso(now + timedelta(seconds=1)))).status_code == 200
    login(client)
    assert client.post("/api/v1/subscribe/add", json={"device_id": "dryer-01"}).json()["success"] is True
    assert report(client, telemetry("not_used", measured_at=iso(now + timedelta(seconds=2)))).json()["data"]["state"] \
        == "stopped"
    states = [item["state"] for item in client.get("/api/v1/notifications").json()]
    assert states == ["stopped", "completed"]
    assert [item["state"] for item in client.get("/api/v1/notifications", params={"limit": 1}).json()] == ["stopped"]


def test_mark_notifications_read_by_id_or_all(client, device, users):
    assert client.post("/api/v1/notifications/read").status_code == 401
    finish_run(client, users, minutes=50)
    client.cookies.clear()
    now = utcnow()
    assert report(client, telemetry(measured_at=iso(now + timedelta(seconds=1)))).status_code == 200
    login(client)
    assert client.post("/api/v1/subscribe/add", json={"device_id": "dryer-01"}).json()["success"] is True
    assert report(client, telemetry("not_used", measured_at=iso(now + timedelta(seconds=2)))).status_code == 200
    newest, oldest = client.get("/api/v1/notifications").json()

    assert client.post("/api/v1/notifications/read", json={"ids": ["not-a-uuid"]}).status_code == 422
    assert client.post("/api/v1/notifications/read", json={"ids": [oldest["id"]]}).json() ==         {"success": True, "updated": 1}
    assert [item["read"] for item in client.get("/api/v1/notifications").json()] == [False, True]

    client.cookies.clear()
    login(client, users[1].email)  # 남의 알림은 읽음 처리되지 않는다.
    assert client.post("/api/v1/notifications/read", json={"ids": [newest["id"]]}).json()["updated"] == 0
    assert client.post("/api/v1/notifications/read").json()["updated"] == 0
    client.cookies.clear()
    login(client)
    assert client.post("/api/v1/notifications/read", json={}).json()["updated"] == 1
    assert [item["read"] for item in client.get("/api/v1/notifications").json()] == [True, True]
    assert client.post("/api/v1/notifications/read").json()["updated"] == 0


def test_run_end_message_uses_the_app_map_name():
    from services.push import run_end_message

    assert run_end_message("completed", "r1-left-2f-07", "1세탁실 왼쪽 2층 7번") == (
        "M-6 건조가 끝났어요", "남자 세탁실 1 · 사용 가능")
    assert run_end_message("stopped", "r2-left-2f-05", "2세탁실 왼쪽 2층 5번") == (
        "M-7 작동이 멈췄어요", "남자 세탁실 2 · 세탁물을 확인해 주세요")


def test_server_dryer_numbers_match_the_app_map():
    """알림의 M-번호는 앱 지도(kDeviceIds)와 같아야 한다."""
    import re
    from pathlib import Path

    from services.dryer_layout import APP_NAMES

    layout = Path(__file__).resolve().parents[2] / "FRONTEND" / "lib" / "core" / "layout.dart"
    if not layout.is_file():
        pytest.skip("FRONTEND이 없는 체크아웃")
    rooms = {0: "남자 세탁실 1", 1: "남자 세탁실 2"}
    app = {device_id: (rooms[int(room)], f"M-{number}")
           for room, number, device_id in re.findall(r"'(\d+):(\d+)': '([^']+)'", layout.read_text(encoding="utf-8"))}
    assert app == APP_NAMES
