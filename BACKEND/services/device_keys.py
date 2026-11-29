"""ESP32 장치 인증키: X-Device-Key 헤더로 받고 DB에는 SHA-256 해시만 저장한다."""
import hashlib
import hmac
import secrets

from fastapi import HTTPException
from fastapi.security import APIKeyHeader

from models.devices import Devices

device_key_header = APIKeyHeader(name="X-Device-Key", scheme_name="DeviceKey", auto_error=False)


def hash_device_key(key: str) -> str:
    return hashlib.sha256(key.encode()).hexdigest()


def issue_device_key(device: Devices) -> str:
    """새 키를 만들어 저장하고 원문을 돌려준다. 이전 키는 즉시 무효가 된다."""
    key = secrets.token_urlsafe(32)
    device.device_key_hash = hash_device_key(key)
    return key


def require_device_key(device: Devices, key: str | None) -> None:
    # 키가 없거나 장치에 키가 발급되지 않았어도 같은 비교를 거쳐 응답 시간을 맞춘다.
    expected = device.device_key_hash or hash_device_key(secrets.token_urlsafe(32))
    valid = hmac.compare_digest(expected, hash_device_key(key or ""))
    if not key or device.device_key_hash is None or not valid:
        raise HTTPException(401, "유효한 장치 인증키가 필요합니다.")
