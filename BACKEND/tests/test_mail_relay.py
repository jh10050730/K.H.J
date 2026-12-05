"""Google Apps Script 중계(docs/gmail-relay.gs)로 인증 메일 발송."""
import json
import urllib.error

import pytest

RELAY_URL = "https://script.google.com/macros/s/test-deployment/exec"
RELAY_SECRET = "test-relay-secret"


class Response:
    def __init__(self, body):
        self.body = body

    def __enter__(self):
        return self

    def __exit__(self, *args):
        pass

    def read(self, size=-1):
        return self.body


@pytest.fixture
def relay(monkeypatch):
    sent = []
    replies = []

    def urlopen(request, timeout=None):
        sent.append((request, timeout))
        return Response(replies.pop(0) if replies else b'{"ok":true}')

    def smtp_must_not_run(*args, **kwargs):
        raise AssertionError("MAIL_RELAY_URL이 있으면 SMTP를 쓰면 안 된다")

    monkeypatch.setenv("MAIL_RELAY_URL", RELAY_URL)
    monkeypatch.setenv("MAIL_RELAY_SECRET", RELAY_SECRET)
    monkeypatch.setattr("auth.auth_email.urllib.request.urlopen", urlopen)
    monkeypatch.setattr("auth.auth_email.smtplib.SMTP_SSL", smtp_must_not_run)
    return sent, replies


def test_signup_code_is_sent_through_relay(client, relay):
    sent, _ = relay
    email = "Relay-User@Example.com"
    assert client.post("/api/v1/signup/email", json={"email": email}).json() == {
        "success": True, "message": "메일 발송 성공"}
    request, timeout = sent[-1]
    assert request.full_url == RELAY_URL and request.get_method() == "POST" and timeout == 15
    body = json.loads(request.data.decode())
    assert set(body) == {"secret", "to", "code", "purpose"}  # 본문은 중계가 만든다.
    assert body["purpose"] == "signup"
    assert body["secret"] == RELAY_SECRET and body["to"] == "relay-user@example.com"
    check = client.post("/api/v1/check/email_code", json={"email": email, "code": body["code"]})
    assert check.json() == {"success": True, "message": "인증 성공", "massage": "인증 성공"}


@pytest.mark.parametrize("reply", [b'{"ok":false,"error":"forbidden"}', b"<html>Sign in</html>", b"[]", b""])
def test_relay_refusal_is_a_safe_failure(client, relay, reply):
    _, replies = relay
    replies.append(reply)
    payload = {"email": "new@example.com"}
    response = client.post("/api/v1/signup/email", json=payload)
    assert response.status_code == 503
    assert "forbidden" not in response.text and RELAY_SECRET not in response.text
    assert client.post("/api/v1/signup/email", json=payload).status_code == 200


def test_relay_network_error_is_a_safe_failure(client, relay, monkeypatch):
    def fail(request, timeout=None):
        raise urllib.error.URLError("timed out")
    with monkeypatch.context() as mock:
        mock.setattr("auth.auth_email.urllib.request.urlopen", fail)
        assert client.post("/api/v1/signup/email", json={"email": "a@example.com"}).status_code == 503


@pytest.mark.parametrize("url, secret", [
    (RELAY_URL, None),
    ("http://script.google.com/macros/s/x/exec", RELAY_SECRET),  # 비밀값을 평문으로 보내지 않는다.
])
def test_incomplete_relay_settings_are_not_used(client, relay, monkeypatch, url, secret):
    sent, _ = relay
    monkeypatch.setenv("MAIL_RELAY_URL", url)
    if secret is None:
        monkeypatch.delenv("MAIL_RELAY_SECRET")
    assert client.post("/api/v1/signup/email", json={"email": "a@example.com"}).status_code == 503
    assert sent == []


def test_brevo_takes_priority_over_relay(client, relay, monkeypatch):
    sent, _ = relay
    monkeypatch.setenv("BREVO_API_KEY", "brevo-key")
    monkeypatch.setenv("MAIL_FROM", "khj@example.com")
    assert client.post("/api/v1/signup/email", json={"email": "a@example.com"}).status_code == 200
    assert sent[-1][0].full_url == "https://api.brevo.com/v3/smtp/email"


def test_verification_mail_is_branded_and_explains_the_code():
    from auth.auth_email import verification_mail

    subject, text, html = verification_mail("123456", "signup")
    assert subject == "[K.H.J] 회원가입 인증번호: 123456"
    assert "J.H.Y" not in subject + text + html
    assert "123456" in text and "5분" in text and "직접 요청하지 않았다면" in text
    # 복사할 때 공백이 붙지 않도록 숫자는 붙여 쓰고 간격은 CSS로 준다.
    assert ">123456</div>" in html
    assert "&nbsp;" not in html
    assert verification_mail("654321", "reset")[0] == "[K.H.J] 비밀번호 찾기 인증번호: 654321"
