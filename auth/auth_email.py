from contextlib import contextmanager
from dataclasses import dataclass
from email.message import EmailMessage
import hashlib
import hmac
import os
import secrets
import smtplib
import ssl
from threading import Lock
from time import monotonic

from fastapi import HTTPException

# The verification store belongs to one API process.
_lock = Lock()
_MAX_RECORDS = 10_000
_LIFETIME = 300
_RESEND_DELAY = 30
_MAX_ATTEMPTS = 5


@dataclass
class Verification:
    code_hash: str
    sent_at: float
    expires_at: float
    pending: bool = True
    attempts: int = 0
    verified: bool = False
    in_use: bool = False


_verifications: dict[tuple[str, str], Verification] = {}


def code_digest(email: str, purpose: str, code: str) -> str:
    secret = os.getenv("EMAIL_CODE_SECRET")
    if not secret:
        raise HTTPException(503, "이메일 인증 설정이 필요합니다.")
    return hmac.new(secret.encode(), f"{email}:{purpose}:{code}".encode(), hashlib.sha256).hexdigest()


def make_and_send_email_number(email: str, purpose: str = "signup"):
    email = str(email).lower()
    sender = os.getenv("GMAIL_ADDRESS")
    password = os.getenv("GMAIL_APP_PASSWORD")
    if not sender or not password:
        raise HTTPException(503, "메일 발송 설정이 필요합니다.")

    key = email, purpose
    code = f"{secrets.randbelow(1_000_000):06d}"
    now = monotonic()
    record = Verification(code_digest(email, purpose, code), now, now + _LIFETIME)
    with _lock:
        previous = _verifications.get(key)
        if previous and (previous.pending or previous.in_use or now - previous.sent_at < _RESEND_DELAY):
            raise HTTPException(429, "인증번호는 30초 후 다시 요청해 주세요.")
        if previous is None and len(_verifications) >= _MAX_RECORDS:
            for expired_key, candidate in list(_verifications.items()):
                if not candidate.pending and not candidate.in_use and now >= candidate.expires_at:
                    del _verifications[expired_key]
            if len(_verifications) >= _MAX_RECORDS:
                raise HTTPException(503, "이메일 인증 요청이 많습니다. 잠시 후 다시 시도해 주세요.")
        _verifications[key] = record

    try:
        message = EmailMessage()
        message["From"], message["To"], message["Subject"] = sender, email, "J.H.Y-이메일 인증번호"
        message.set_content("인증 번호는 " + code + " 입니다.")
        with smtplib.SMTP_SSL("smtp.gmail.com", 465, context=ssl.create_default_context(), timeout=10) as smtp:
            smtp.login(sender, password)
            smtp.send_message(message)
    except BaseException as error:
        with _lock:
            if _verifications.get(key) is record:
                if previous is None:
                    del _verifications[key]
                else:
                    _verifications[key] = previous
        if isinstance(error, (smtplib.SMTPException, OSError)):
            raise HTTPException(503, "메일을 발송하지 못했습니다. 잠시 후 다시 시도해 주세요.") from None
        raise

    with _lock:
        record.sent_at = monotonic()
        record.expires_at = record.sent_at + _LIFETIME
        record.pending = False
    return {"success": True, "message": "메일 발송 성공"}


def _check_code(key: tuple[str, str], code: str) -> dict:
    record = _verifications.get(key)
    if record is None or record.pending:
        return {"success": False, "massage": "이메일이 옳지 않습니다."}
    if record.in_use:
        return {"success": False, "massage": "인증 실패"}
    if monotonic() >= record.expires_at:
        del _verifications[key]
        return {"success": False, "massage": "시간 초과"}
    if record.verified or record.attempts >= _MAX_ATTEMPTS:
        return {"success": False, "massage": "인증 실패"}
    if not hmac.compare_digest(record.code_hash, code_digest(*key, code)):
        record.attempts += 1
        return {"success": False, "massage": "인증 실패"}
    return {"success": True, "massage": "인증 성공"}


def check_email_number(email: str, code: str) -> dict:
    key = str(email).lower(), "signup"
    with _lock:
        result = _check_code(key, code)
        if result["success"]:
            _verifications[key].verified = True
        return result


@contextmanager
def consume_email_verification(email: str, purpose: str = "signup", *, code: str | None = None):
    """Reserve a proof until the signup or reset session is committed."""
    key = str(email).lower(), purpose
    with _lock:
        if code is None:
            record = _verifications.get(key)
            valid = bool(record and record.verified and not record.in_use and monotonic() < record.expires_at)
            result = {"success": valid}
        else:
            result = _check_code(key, code)
            record = _verifications.get(key)
        if result["success"]:
            record.in_use = True

    try:
        yield result
    except BaseException:
        if result["success"]:
            with _lock:
                record.in_use = False
        raise
    else:
        if result["success"]:
            with _lock:
                if _verifications.get(key) is record:
                    del _verifications[key]


def clear_email_verifications(email: str) -> None:
    with _lock:
        for purpose in ("signup", "reset"):
            _verifications.pop((email.lower(), purpose), None)
