"""Brevo HTTP API 메일 발송 (Render 무료 플랜은 SMTP 포트가 막혀 있다)."""
import io
import json
import re
import urllib.error

import pytest

BREVO_KEY = "test-brevo-api-key"


@pytest.fixture
def brevo(monkeypatch):
    sent = []

    class Response:
        status = 201

        def __enter__(self):
            return self

        def __exit__(self, *args):
            pass

    def urlopen(request, timeout=None):
        sent.append((request, timeout))
        return Response()

    def smtp_must_not_run(*args, **kwargs):
        raise AssertionError("BREVO_API_KEY가 있으면 SMTP를 쓰면 안 된다")

    monkeypatch.setenv("BREVO_API_KEY", BREVO_KEY)
    monkeypatch.setenv("MAIL_FROM", "khj-sender@example.com")
    monkeypatch.setattr("auth.auth_email.urllib.request.urlopen", urlopen)
    monkeypatch.setattr("auth.auth_email.smtplib.SMTP_SSL", smtp_must_not_run)
    return sent


def body_of(request):
    return json.loads(request.data.decode())


def test_signup_code_is_sent_through_brevo(client, brevo):
    email = "Brevo-User@Example.com"
    response = client.post("/api/v1/signup/email", json={"email": email})
    assert response.json() == {"success": True, "message": "메일 발송 성공"}
    request, timeout = brevo[-1]
    assert request.full_url == "https://api.brevo.com/v3/smtp/email"
    assert request.get_method() == "POST"
    assert request.get_header("Api-key") == BREVO_KEY
    assert timeout == 10
    body = body_of(request)
    assert body["sender"] == {"name": "K.H.J", "email": "khj-sender@example.com"}
    assert body["to"] == [{"email": "brevo-user@example.com"}]
    code = re.search(r"[0-9]{6}", body["textContent"]).group()
    check = client.post("/api/v1/check/email_code", json={"email": email, "code": code})
    assert check.json() == {"success": True, "message": "인증 성공", "massage": "인증 성공"}


def test_gmail_address_is_used_as_brevo_sender_when_mail_from_is_unset(client, brevo, monkeypatch):
    monkeypatch.delenv("MAIL_FROM")
    monkeypatch.setenv("MAIL_FROM_NAME", "기숙사 건조기")
    assert client.post("/api/v1/signup/email", json={"email": "a@example.com"}).status_code == 200
    assert body_of(brevo[-1][0])["sender"] == {"name": "기숙사 건조기", "email": "sender@example.com"}


@pytest.mark.parametrize("error", [
    urllib.error.HTTPError("https://api.brevo.com/v3/smtp/email", 401, "Unauthorized", {},
                           io.BytesIO(b'{"message":"Key not found secret-detail"}')),
    urllib.error.URLError("timed out"),
    TimeoutError("timed out"),
])
def test_brevo_failure_is_safe_and_retryable(client, brevo, monkeypatch, error):
    def fail(request, timeout=None):
        raise error
    payload = {"email": "new@example.com"}
    with monkeypatch.context() as mock:
        mock.setattr("auth.auth_email.urllib.request.urlopen", fail)
        response = client.post("/api/v1/signup/email", json=payload)
    assert response.status_code == 503
    assert "secret-detail" not in response.text and BREVO_KEY not in response.text
    # 실패한 요청은 30초 재요청 제한에 걸리지 않는다.
    assert client.post("/api/v1/signup/email", json=payload).status_code == 200


def test_brevo_without_sender_is_not_configured(client, brevo, monkeypatch):
    monkeypatch.delenv("MAIL_FROM")
    monkeypatch.delenv("GMAIL_ADDRESS")
    response = client.post("/api/v1/signup/email", json={"email": "a@example.com"})
    assert response.status_code == 503
    assert brevo == []


def test_password_reset_mail_also_uses_brevo(client, users, brevo):
    user = users[0]
    result = client.post("/api/v1/forget/password",
                         json={"email": user.email, "name": user.name, "number": user.number})
    assert result.json()["success"] is True
    assert body_of(brevo[-1][0])["to"] == [{"email": user.email}]
