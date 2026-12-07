import pytest
from conftest import PASSWORD, PASSWORD_HASH
from pwdlib import PasswordHash

from models.users import Users

SCHOOL_EMAIL = "student@dsm.hs.kr"


@pytest.fixture(autouse=True)
def school_only(monkeypatch):
    monkeypatch.setenv("ALLOWED_EMAIL_DOMAINS", "dsm.hs.kr")


@pytest.fixture
def school_user(db):
    row = Users(email=SCHOOL_EMAIL, password_hash=PASSWORD_HASH, name="학생", number="2101")
    db.add(row)
    db.commit()
    return row


def test_school_email_can_log_in(client, school_user):
    result = client.post("/api/v1/users/login", json={"email": SCHOOL_EMAIL, "password": PASSWORD})
    assert result.status_code == 200, result.text


def test_other_domain_cannot_log_in_even_with_correct_password(client, users):
    result = client.post("/api/v1/users/login", json={"email": "user@example.com", "password": PASSWORD})
    assert result.status_code == 403
    assert "@dsm.hs.kr" in result.json()["detail"]


def test_lookalike_domains_are_rejected(client):
    for email in ("a@dsm.hs.kr.evil.com", "a@xdsm.hs.kr", "a@sub.dsm.hs.kr"):
        result = client.post("/api/v1/users/login", json={"email": email, "password": PASSWORD})
        assert result.status_code == 403, email


def test_registered_admins_with_other_domains_can_log_in(client, db, monkeypatch):
    # 관리자 이메일 두 개를 따로 등록해 둔 운영 설정과 같은 모양.
    monkeypatch.setenv("ADMIN_EMAILS", "admin@example.com, Second.Admin@gmail.com")
    db.add(Users(email="admin@example.com", password_hash=PasswordHash.recommended().hash(PASSWORD),
                 name="관리자1", number="9001"))
    db.add(Users(email="second.admin@gmail.com", password_hash=PasswordHash.recommended().hash(PASSWORD),
                 name="관리자2", number="9002"))
    db.commit()
    for email in ("admin@example.com", "second.admin@gmail.com"):
        result = client.post("/api/v1/users/login", json={"email": email, "password": PASSWORD})
        assert result.status_code == 200, result.text
        assert result.json()["is_admin"] is True


def test_admin_exemption_does_not_open_the_domain(client, db, monkeypatch):
    # 관리자가 gmail이어도 다른 gmail 사용자는 여전히 막힌다.
    monkeypatch.setenv("ADMIN_EMAILS", "second.admin@gmail.com")
    db.add(Users(email="someone@gmail.com", password_hash=PASSWORD_HASH, name="외부인", number="9003"))
    db.commit()
    result = client.post("/api/v1/users/login", json={"email": "someone@gmail.com", "password": PASSWORD})
    assert result.status_code == 403
    assert client.post("/api/v1/signup/email", json={"email": "other@gmail.com"}).status_code == 403


def test_signup_code_and_signup_reject_other_domains(client, fake_smtp):
    result = client.post("/api/v1/signup/email", json={"email": "new@gmail.com"})
    assert result.status_code == 403
    assert not fake_smtp
    result = client.post("/api/v1/users/signup", json={
        "email": "new@gmail.com", "password": PASSWORD, "name": "새학생", "number": "2102", "gender": "male"})
    assert result.status_code in (403, 422)


def test_registered_email_cannot_sign_up_again_in_any_case(client, school_user, fake_smtp):
    for email in (SCHOOL_EMAIL, SCHOOL_EMAIL.upper(), "Student@DSM.hs.kr"):
        result = client.post("/api/v1/signup/email", json={"email": email})
        assert result.status_code == 409, email
        assert result.json()["detail"] == "이미 사용중인 이메일입니다."
        result = client.post("/api/v1/users/signup", json={
            "email": email, "password": PASSWORD, "name": "중복", "number": "2199", "gender": "male"})
        assert result.status_code == 409, email
    assert not fake_smtp


def test_signup_code_is_sent_to_school_email(client, fake_smtp):
    result = client.post("/api/v1/signup/email", json={"email": "new@dsm.hs.kr"})
    assert result.status_code == 200, result.text
    assert len(fake_smtp) == 1
