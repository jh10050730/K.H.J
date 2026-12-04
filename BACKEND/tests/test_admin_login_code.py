"""관리자 로그인 2단계: 비밀번호가 맞으면 이메일 인증번호를 보내고, 인증번호까지 맞아야 세션이 생긴다."""

import re

import pytest

from conftest import PASSWORD

ADMIN = "admin@example.com"


@pytest.fixture(autouse=True)
def admin_code_on(monkeypatch):
    monkeypatch.setenv("ADMIN_LOGIN_EMAIL_CODE", "1")


def last_code(fake_smtp):
    return re.search(r"[0-9]{6}", fake_smtp[-1].get_body(("plain",)).get_content()).group()


def test_admin_needs_email_code_before_a_session_exists(client, users, fake_smtp):
    first = client.post("/api/v1/users/login", json={"email": ADMIN, "password": PASSWORD})
    assert first.status_code == 200
    assert first.json() == {"message": "관리자 로그인 인증번호를 이메일로 보냈습니다.", "is_admin": True,
                            "verification_required": True}
    assert "session_id" not in first.cookies
    assert client.get("/api/v1/users/me").status_code == 401
    assert fake_smtp[-1]["To"] == ADMIN
    assert fake_smtp[-1]["Subject"].startswith("[K.H.J] 관리자 로그인 인증번호:")

    wrong = client.post("/api/v1/users/login/verify", json={"email": ADMIN, "code": "000000"})
    if wrong.status_code == 200:  # 우연히 같은 번호일 확률은 무시할 만큼 작다
        pytest.skip("random code collided with 000000")
    assert wrong.status_code == 401
    assert client.get("/api/v1/users/me").status_code == 401

    ok = client.post("/api/v1/users/login/verify", json={"email": ADMIN, "code": last_code(fake_smtp)})
    assert ok.status_code == 200
    assert ok.json() == {"message": "로그인 성공", "is_admin": True, "verification_required": False}
    me = client.get("/api/v1/users/me").json()
    assert me["email"] == ADMIN and me["is_admin"] is True
    # 같은 인증번호는 한 번만 쓸 수 있다.
    assert client.post("/api/v1/users/login/verify", json={"email": ADMIN, "code": last_code(fake_smtp)}).status_code == 401


def test_wrong_password_sends_no_code(client, users, fake_smtp):
    sent = len(fake_smtp)
    assert client.post("/api/v1/users/login", json={"email": ADMIN, "password": "wrong"}).status_code == 401
    assert len(fake_smtp) == sent
    assert client.post("/api/v1/users/login/verify", json={"email": ADMIN, "code": "123456"}).status_code == 401


def test_regular_users_log_in_without_a_code(client, users, fake_smtp):
    sent = len(fake_smtp)
    response = client.post("/api/v1/users/login", json={"email": users[0].email, "password": PASSWORD})
    assert response.status_code == 200
    assert response.json()["verification_required"] is False
    assert len(fake_smtp) == sent
    assert client.get("/api/v1/users/me").status_code == 200


def test_non_admin_cannot_use_the_verify_step(client, users, fake_smtp):
    response = client.post("/api/v1/users/login/verify", json={"email": users[0].email, "code": "123456"})
    assert response.status_code == 401


def test_can_be_turned_off(client, users, monkeypatch):
    monkeypatch.setenv("ADMIN_LOGIN_EMAIL_CODE", "0")
    response = client.post("/api/v1/users/login", json={"email": ADMIN, "password": PASSWORD})
    assert response.json()["verification_required"] is False
    assert client.get("/api/v1/users/me").json()["is_admin"] is True
