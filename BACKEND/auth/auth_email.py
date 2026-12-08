import hashlib
import hmac
import json
import os
import secrets
import smtplib
import ssl
import urllib.request
from contextlib import contextmanager
from dataclasses import dataclass
from email.message import EmailMessage
from threading import Lock
from time import monotonic

from fastapi import HTTPException

# Render 무료 플랜처럼 SMTP 포트(25·465·587)가 막힌 곳에서는 HTTPS(443)로 보낸다(Brevo API 또는 Gmail 중계).
BREVO_URL = "https://api.brevo.com/v3/smtp/email"
_PURPOSE_TEXT = {"signup": "회원가입", "reset": "비밀번호 찾기", "admin_login": "관리자 로그인"}
_ACCENT = "#9443F9"


def verification_mail(code: str, purpose: str = "signup") -> tuple[str, str, str]:
    """인증 메일의 (제목, 일반 텍스트 본문, HTML 본문).

    Gmail 중계(docs/gmail-relay.gs)도 같은 문구를 쓴다. 바꿀 때는 두 곳을 함께 고친다.
    """
    what = _PURPOSE_TEXT.get(purpose, "이메일 확인")
    minutes = _LIFETIME // 60
    subject = f"[K.H.J] {what} 인증번호: {code}"
    text = "\n".join([
        "안녕하세요, K.H.J 기숙사 건조기 알림입니다.",
        "",
        f"{what}을 위한 이메일 인증번호를 알려 드려요.",
        "",
        f"    인증번호: {code}",
        "",
        "앱의 인증번호 입력 칸에 위 6자리 숫자를 입력해 주세요.",
        f"인증번호는 {minutes}분 동안만 쓸 수 있어요. 시간이 지났다면 앱에서 다시 요청해 주세요.",
        "",
        "직접 요청하지 않았다면 이 메일은 무시해 주세요. 다른 사람이 이메일 주소를 잘못 입력했을 수 있어요.",
        "",
        "K.H.J 팀 드림",
        "이 메일은 발신 전용이라 답장을 받을 수 없어요.",
    ])
    html = f"""<!DOCTYPE html>
<html lang="ko"><body style="margin:0;padding:0;background:#f4f4f7;">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#f4f4f7;padding:32px 12px;">
<tr><td align="center">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:480px;background:#ffffff;border-radius:16px;overflow:hidden;font-family:Apple SD Gothic Neo,Malgun Gothic,sans-serif;color:#111111;">
<tr><td style="background:{_ACCENT};padding:22px 28px;color:#ffffff;font-size:22px;font-weight:700;letter-spacing:1px;">K.H.J</td></tr>
<tr><td style="padding:28px 28px 8px;">
<p style="margin:0 0 6px;font-size:13px;color:{_ACCENT};font-weight:700;">기숙사 건조기 알림</p>
<p style="margin:0 0 18px;font-size:20px;font-weight:700;line-height:1.4;">{what} 인증번호를 알려 드려요</p>
<p style="margin:0 0 20px;font-size:15px;line-height:1.6;color:#444444;">앱의 인증번호 입력 칸에 아래 6자리 숫자를 입력해 주세요.</p>
<!-- 숫자 사이 간격은 letter-spacing으로만 준다. 공백 문자를 넣으면 복사할 때 함께 붙는다. -->
<div style="background:#f3ecfe;border:1px solid #d9c2fc;border-radius:12px;padding:18px 0;text-align:center;font-size:32px;font-weight:700;letter-spacing:10px;text-indent:10px;color:#3d1477;">{code}</div>
<p style="margin:18px 0 0;font-size:14px;line-height:1.6;color:#444444;">인증번호는 <b>{minutes}분</b> 동안만 쓸 수 있어요. 시간이 지났다면 앱에서 다시 요청해 주세요.</p>
</td></tr>
<tr><td style="padding:20px 28px 26px;">
<p style="margin:0;padding-top:16px;border-top:1px solid #eeeeee;font-size:12px;line-height:1.6;color:#888888;">직접 요청하지 않았다면 이 메일은 무시해 주세요. 다른 사람이 이메일 주소를 잘못 입력했을 수 있어요.<br>이 메일은 발신 전용이라 답장을 받을 수 없어요.</p>
</td></tr>
</table>
<p style="margin:14px 0 0;font-size:11px;color:#aaaaaa;font-family:sans-serif;">K.H.J 팀</p>
</td></tr></table>
</body></html>"""
    return subject, text, html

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


def _mail_transport() -> tuple[str, str, str]:
    """(방식, 보내는 주소 또는 중계 URL, 비밀값).

    우선순위: BREVO_API_KEY → MAIL_RELAY_URL(Google Apps Script 중계, docs/gmail-relay.gs) → Gmail SMTP.
    """
    api_key = os.getenv("BREVO_API_KEY")
    relay_url = os.getenv("MAIL_RELAY_URL")
    sender = os.getenv("MAIL_FROM") or os.getenv("GMAIL_ADDRESS")
    if api_key:
        if sender:
            return "brevo", sender, api_key
    elif relay_url:
        relay_secret = os.getenv("MAIL_RELAY_SECRET")
        if relay_url.startswith("https://") and relay_secret:
            return "relay", relay_url, relay_secret
    else:
        password = os.getenv("GMAIL_APP_PASSWORD")
        if sender and password:
            return "smtp", sender, password
    raise HTTPException(503, "메일 발송 설정이 필요합니다.")


def _send_via_relay(url: str, secret: str, to: str, code: str, purpose: str) -> None:
    """Apps Script 중계는 인증번호만 받아 본문을 직접 만든다(비밀값이 새도 임의 메일은 못 보냄).

    Apps Script 웹 앱은 POST에 302로 응답하고 결과는 리디렉션된 주소에서 GET으로 받는다.
    urllib은 POST의 302를 본문 없는 GET으로 따라가므로 그대로 동작한다. 결과는 항상 200이라
    응답 JSON의 ok 값으로 성공 여부를 판단한다.
    """
    payload = json.dumps({"secret": secret, "to": to, "code": code, "purpose": purpose}).encode()
    request = urllib.request.Request(url, data=payload, method="POST",
                                     headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(request, timeout=15) as response:
        raw = response.read(4096)
    try:
        result = json.loads(raw)
    except ValueError:
        raise OSError("mail relay returned a non-JSON response") from None
    if not isinstance(result, dict) or result.get("ok") is not True:
        raise OSError("mail relay refused the request")


def _send_mail(transport: tuple[str, str, str], to: str, code: str, purpose: str = "signup") -> None:
    kind, sender, secret = transport
    if kind == "relay":
        _send_via_relay(sender, secret, to, code, purpose)
        return
    subject, text, html = verification_mail(code, purpose)
    if kind == "brevo":
        payload = {
            "sender": {"name": os.getenv("MAIL_FROM_NAME") or "K.H.J", "email": sender},
            "to": [{"email": to}],
            "subject": subject,
            "textContent": text,
            "htmlContent": html,
        }
        request = urllib.request.Request(
            BREVO_URL, data=json.dumps(payload).encode(), method="POST",
            headers={"api-key": secret, "Content-Type": "application/json", "Accept": "application/json"})
        # 4xx·5xx는 urllib.error.HTTPError(OSError)로 올라온다.
        with urllib.request.urlopen(request, timeout=10):
            return
    message = EmailMessage()
    message["From"], message["To"], message["Subject"] = sender, to, subject
    message.set_content(text)
    message.add_alternative(html, subtype="html")
    with smtplib.SMTP_SSL("smtp.gmail.com", 465, context=ssl.create_default_context(), timeout=10) as smtp:
        smtp.login(sender, secret)
        smtp.send_message(message)


def make_and_send_email_number(email: str, purpose: str = "signup", send_to: list[str] | None = None):
    """[email](계정)에 묶인 인증번호를 만들어 보낸다. [send_to]가 있으면 계정 이메일 대신 그 주소들로 보낸다
    (예: 관리자 계정 하나의 로그인 인증번호를 관리자 여러 명이 받는 경우). 한 곳이라도 보내지면 성공."""
    email = str(email).lower()
    recipients = [str(r).lower() for r in (send_to or [email])]
    transport = _mail_transport()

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
        failures = []
        for recipient in recipients:
            try:
                _send_mail(transport, recipient, code, purpose)
            except (smtplib.SMTPException, OSError) as failure:
                failures.append(failure)
        if len(failures) == len(recipients):
            raise failures[0]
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


def _code_result(success: bool, text: str) -> dict:
    """Notion 명세의 오타 키(massage)를 유지하면서 다른 API와 같은 message도 함께 준다."""
    return {"success": success, "message": text, "massage": text}


def _check_code(key: tuple[str, str], code: str) -> dict:
    record = _verifications.get(key)
    if record is None or record.pending:
        return _code_result(False, "이메일이 옳지 않습니다.")
    if record.in_use:
        return _code_result(False, "인증 실패")
    if monotonic() >= record.expires_at:
        del _verifications[key]
        return _code_result(False, "시간 초과")
    # 이미 확인된 번호를 다시 넣어도(가입 단계에서 학번 중복 등으로 실패한 뒤 재시도) 성공으로 둔다.
    if record.attempts >= _MAX_ATTEMPTS:
        return _code_result(False, "인증 실패")
    if not hmac.compare_digest(record.code_hash, code_digest(*key, code)):
        record.attempts += 1
        return _code_result(False, "인증 실패")
    return _code_result(True, "인증 성공")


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
