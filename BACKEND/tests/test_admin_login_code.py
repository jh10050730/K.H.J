"""관리자 로그인 2단계: 비밀번호 → 인증번호 받을 이메일 고르기 → 인증번호 확인 → 세션."""

import re

import pytest

from conftest import PASSWORD

ADMIN = "admin@example.com"


@pytest.fixture(autouse=True)
def admin_code_on(monkeypatch):
    monkeypatch.setenv("ADMIN_LOGIN_EMAIL_CODE", "1")
    monkeypatch.setenv("ADMIN_LOGIN_CODE_EMAILS", "jh10050730@example.com, Kimyejun978@example.com")


def code_in(mail):
    return re.search(r"[0-9]{6}", mail.get_body(("plain",)).get_content()).group()


def login(client, **extra):
    return client.post("/api/v1/users/login", json={"email": ADMIN, "password": PASSWORD, **extra})


def test_admin_picks_an_email_then_logs_in_with_the_code(client, users, fake_smtp):
    sent = len(fake_smtp)
    first = login(client)
    assert first.status_code == 200
    assert first.json() == {
        "message": "인증번호를 받을 이메일을 골라 주세요.", "is_admin": True, "verification_required": True,
        "code_email_options": ["jh1*****@example.com", "kim*****@example.com"], "code_sent": False}
    assert len(fake_smtp) == sent  # 고르기 전에는 메일을 보내지 않는다
    assert "session_id" not in first.cookies
    assert client.get("/api/v1/users/me").status_code == 401

    chosen = login(client, code_email_index=1)
    assert chosen.status_code == 200
    assert chosen.json()["code_sent"] is True
    assert chosen.json()["message"] == "kim*****@example.com(으)로 인증번호를 보냈습니다."
    mails = fake_smtp[sent:]
    assert [m["To"] for m in mails] == ["kimyejun978@example.com"]  # 고른 주소로만
    assert mails[0]["Subject"].startswith("[K.H.J] 관리자 로그인 인증번호:")
    assert client.get("/api/v1/users/me").status_code == 401

    code = code_in(mails[0])
    wrong = "000000" if code != "000000" else "111111"
    assert client.post("/api/v1/users/login/verify", json={"email": ADMIN, "code": wrong}).status_code == 401
    ok = client.post("/api/v1/users/login/verify", json={"email": ADMIN, "code": code})
    assert ok.status_code == 200
    assert ok.json()["is_admin"] is True
    me = client.get("/api/v1/users/me").json()
    assert me["email"] == ADMIN and me["is_admin"] is True
    # 같은 인증번호는 한 번만 쓸 수 있다.
    assert client.post("/api/v1/users/login/verify", json={"email": ADMIN, "code": code}).status_code == 401


def test_out_of_range_choice_is_rejected(client, users, fake_smtp):
    sent = len(fake_smtp)
    assert login(client, code_email_index=5).status_code == 422
    assert len(fake_smtp) == sent


def test_wrong_password_reveals_no_emails_and_sends_nothing(client, users, fake_smtp):
    sent = len(fake_smtp)
    response = client.post("/api/v1/users/login",
                           json={"email": ADMIN, "password": "wrong", "code_email_index": 0})
    assert response.status_code == 401
    assert "example.com" not in response.text
    assert len(fake_smtp) == sent


def test_without_a_list_the_code_goes_to_the_admin_account(client, users, fake_smtp, monkeypatch):
    monkeypatch.delenv("ADMIN_LOGIN_CODE_EMAILS")
    assert login(client).json()["code_email_options"] == ["adm*****@example.com"]
    assert login(client, code_email_index=0).json()["code_sent"] is True
    assert fake_smtp[-1]["To"] == ADMIN


def test_regular_users_log_in_without_a_code(client, users, fake_smtp):
    sent = len(fake_smtp)
    response = client.post("/api/v1/users/login", json={"email": users[0].email, "password": PASSWORD})
    assert response.status_code == 200
    assert response.json()["verification_required"] is False
    assert response.json()["code_email_options"] == []
    assert len(fake_smtp) == sent
    assert client.get("/api/v1/users/me").status_code == 200


def test_non_admin_cannot_use_the_verify_step(client, users):
    response = client.post("/api/v1/users/login/verify", json={"email": users[0].email, "code": "123456"})
    assert response.status_code == 401


def test_can_be_turned_off(client, users, monkeypatch):
    monkeypatch.setenv("ADMIN_LOGIN_EMAIL_CODE", "0")
    assert login(client).json()["verification_required"] is False
    assert client.get("/api/v1/users/me").json()["is_admin"] is True
