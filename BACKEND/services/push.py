"""FCM(Firebase Cloud Messaging) HTTP v1로 앱에 푸시 알림을 보낸다.

환경변수 FCM_SERVICE_ACCOUNT_JSON에 Firebase 서비스 계정 키(JSON 전체)를 넣으면 켜진다.
없으면 알림을 보내지 않고 나머지 기능은 그대로 동작한다.
firebase-admin 대신 이미 설치된 cryptography로 OAuth 토큰(JWT)을 직접 서명한다.
"""
import base64
import json
import logging
import os
import time
import urllib.error
import urllib.parse
import urllib.request
from collections.abc import Iterable
from threading import Lock
from uuid import UUID

from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding
from sqlalchemy import delete, select

from database.connection import SessionLocal
from models.push_token import PushToken
from services.dryer_layout import app_name

logger = logging.getLogger(__name__)

SCOPE = "https://www.googleapis.com/auth/firebase.messaging"
FCM_URL = "https://fcm.googleapis.com/v1/projects/{project}/messages:send"
DEFAULT_TOKEN_URI = "https://oauth2.googleapis.com/token"

# 앱이 스스로 띄우는 알림(live_app_state.dart의 _notifyEnded)과 같은 문구: 제목은 M-번호, 본문은 세탁실.
RUN_END_MESSAGES = {
    "completed": ("{name} 건조가 끝났어요", "{room} · 사용 가능"),
    "stopped": ("{name} 작동이 멈췄어요", "{room} · 세탁물을 확인해 주세요"),
}

_token_lock = Lock()
_cached_token: tuple[str, str, float] | None = None  # (client_email, access_token, expires_at)


def service_account() -> dict | None:
    raw = os.getenv("FCM_SERVICE_ACCOUNT_JSON")
    if not raw:
        return None
    try:
        account = json.loads(raw)
    except ValueError:
        logger.warning("FCM_SERVICE_ACCOUNT_JSON is not valid JSON; push is disabled.")
        return None
    if not all(account.get(key) for key in ("project_id", "client_email", "private_key")):
        logger.warning("FCM_SERVICE_ACCOUNT_JSON is missing fields; push is disabled.")
        return None
    return account


def _b64(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def _signed_jwt(account: dict, now: int) -> str:
    header = {"alg": "RS256", "typ": "JWT"}
    claims = {"iss": account["client_email"], "scope": SCOPE,
              "aud": account.get("token_uri") or DEFAULT_TOKEN_URI, "iat": now, "exp": now + 3600}
    signing_input = _b64(json.dumps(header).encode()) + "." + _b64(json.dumps(claims).encode())
    key = serialization.load_pem_private_key(account["private_key"].encode(), password=None)
    signature = key.sign(signing_input.encode(), padding.PKCS1v15(), hashes.SHA256())
    return signing_input + "." + _b64(signature)


def access_token(account: dict) -> str:
    """서비스 계정으로 OAuth 액세스 토큰을 받는다(만료 5분 전까지 재사용)."""
    global _cached_token
    with _token_lock:
        now = time.time()
        if _cached_token and _cached_token[0] == account["client_email"] and now < _cached_token[2] - 300:
            return _cached_token[1]
        body = urllib.parse.urlencode({
            "grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer",
            "assertion": _signed_jwt(account, int(now)),
        }).encode()
        request = urllib.request.Request(account.get("token_uri") or DEFAULT_TOKEN_URI, data=body, method="POST",
                                         headers={"Content-Type": "application/x-www-form-urlencoded"})
        with urllib.request.urlopen(request, timeout=10) as response:
            result = json.loads(response.read(65536))
        _cached_token = (account["client_email"], result["access_token"], now + int(result.get("expires_in", 3600)))
        return result["access_token"]


def _is_unregistered(error: urllib.error.HTTPError) -> bool:
    """앱 삭제·토큰 만료 등으로 더 이상 쓸 수 없는 토큰인지(FCM UNREGISTERED / 404)."""
    if error.code == 404:
        return True
    try:
        details = json.loads(error.read(65536)).get("error", {}).get("details", [])
    except (ValueError, AttributeError, OSError):
        return False
    return any(isinstance(item, dict) and item.get("errorCode") == "UNREGISTERED" for item in details)


def send_to_token(account: dict, token: str, title: str, body: str, data: dict[str, str]) -> bool:
    """푸시 한 건을 보낸다. 토큰이 무효면 False(호출한 쪽에서 삭제), 그 밖의 실패는 예외."""
    message = {"message": {
        "token": token,
        "notification": {"title": title, "body": body},
        "data": data,
        "android": {"priority": "high", "notification": {"sound": "default"}},
        "apns": {"payload": {"aps": {"sound": "default"}}},
    }}
    request = urllib.request.Request(
        FCM_URL.format(project=account["project_id"]), data=json.dumps(message).encode(), method="POST",
        headers={"Authorization": "Bearer " + access_token(account), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(request, timeout=10):
            return True
    except urllib.error.HTTPError as error:
        if _is_unregistered(error):
            return False
        raise


def open_session():
    return SessionLocal()


def notify_users(user_ids: Iterable[bytes], title: str, body: str, data: dict[str, str],
                 user_data: dict[bytes, dict[str, str]] | None = None) -> int:
    """사용자들의 모든 기기로 보낸다. user_data는 사용자별로 data에 더할 값이다.
    무효 토큰은 지운다. 보낸 건수를 돌려준다(실패해도 예외 없음)."""
    user_ids = list(dict.fromkeys(user_ids))
    user_data = user_data or {}
    account = service_account()
    if not user_ids or account is None:
        return 0
    sent = 0
    db = open_session()
    try:
        rows = db.execute(select(PushToken.token, PushToken.user_id).where(PushToken.user_id.in_(user_ids))).all()
        stale = []
        for token, user_id in rows:
            try:
                if send_to_token(account, token, title, body, {**data, **user_data.get(user_id, {})}):
                    sent += 1
                else:
                    stale.append(token)
            except (OSError, ValueError, KeyError) as error:
                logger.warning("FCM push failed (%s).", type(error).__name__)
        if stale:
            db.execute(delete(PushToken).where(PushToken.token.in_(stale)))
            db.commit()
    except Exception:  # 알림 실패가 장치 보고 처리에 영향을 주면 안 된다.
        logger.exception("FCM push batch failed.")
        db.rollback()
    finally:
        db.close()
    return sent


def run_end_message(state: str, device_id: str, device_name: str) -> tuple[str, str]:
    """배치도에 있는 건조기는 앱 지도 이름(M-3, 남자 세탁실 1)으로, 없으면 등록된 장치 이름으로 쓴다."""
    title, body = RUN_END_MESSAGES[state]
    room, name = app_name(device_id) or (None, device_name)
    if room is None:
        body = "빨래를 꺼내 주세요." if state == "completed" else "세탁물을 확인해 주세요."
    return title.format(name=name), body.format(room=room)


def notify_run_end(device_id: str, device_name: str, state: str,
                   recipients: list[tuple[bytes, bytes | None]]) -> int:
    """건조 완료·작동 중단 시 그 건조기를 선택(구독)했던 사용자에게 알린다.
    recipients는 (사용자 ID, 알림 이력 ID)이며, 이력 ID는 data.notification_id로 보낸다."""
    if state not in RUN_END_MESSAGES:
        return 0
    title, body = run_end_message(state, device_id, device_name)
    user_data = {user_id: {"notification_id": str(UUID(bytes=notification_id))}
                 for user_id, notification_id in recipients if notification_id}
    return notify_users([user_id for user_id, _ in recipients], title, body,
                        {"type": "run_end", "device_id": device_id, "state": state}, user_data)
