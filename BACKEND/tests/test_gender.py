"""회원 성별(male·female): 가입 때 받고, 프로필에서 보이고 바꿀 수 있다."""

import re

from sqlalchemy import create_engine, inspect, text
from sqlalchemy.pool import StaticPool

from conftest import PASSWORD
from database.auto_migrate import add_missing_columns


def verified(client, fake_smtp, email):
    client.post("/api/v1/signup/email", json={"email": email})
    code = re.search(r"[0-9]{6}", fake_smtp[-1].get_body(("plain",)).get_content()).group()
    client.post("/api/v1/check/email_code", json={"email": email, "code": code})


def signup(client, email, number, **extra):
    data = {"email": email, "password": PASSWORD, "name": "새사용자", "number": number, **extra}
    return client.post("/api/v1/users/signup", json=data)


def test_signup_requires_a_known_gender(client, fake_smtp):
    verified(client, fake_smtp, "g1@example.com")
    assert signup(client, "g1@example.com", "4001").status_code == 422
    assert signup(client, "g1@example.com", "4001", gender="other").status_code == 422
    assert signup(client, "g1@example.com", "4001", gender="female").status_code == 200


def test_gender_is_in_profile_and_cannot_be_changed(client, fake_smtp):
    verified(client, fake_smtp, "g2@example.com")
    assert signup(client, "g2@example.com", "4002", gender="male").status_code == 200
    login = client.post("/api/v1/users/login", json={"email": "g2@example.com", "password": PASSWORD})
    assert login.status_code == 200
    assert client.get("/api/v1/users/me").json()["gender"] == "male"
    changed = client.patch("/api/v1/users/me", json={"gender": "female"})
    assert changed.status_code == 409
    assert changed.json()["detail"] == "성별은 가입할 때 정한 뒤에는 바꿀 수 없습니다."
    assert client.get("/api/v1/users/me").json()["gender"] == "male"
    # 같은 값을 보내는 것은 바꾸는 것이 아니라 괜찮다.
    assert client.patch("/api/v1/users/me", json={"gender": "male"}).status_code == 200
    assert client.patch("/api/v1/users/me", json={"gender": "x"}).status_code == 422
    # 이름만 바꿔도 성별은 그대로다.
    assert client.patch("/api/v1/users/me", json={"name": "바뀐이름"}).json()["gender"] == "male"


def test_existing_users_without_gender_can_set_it_once(client, users):
    login = client.post("/api/v1/users/login", json={"email": users[0].email, "password": PASSWORD})
    assert login.status_code == 200
    assert client.get("/api/v1/users/me").json()["gender"] is None
    assert client.patch("/api/v1/users/me", json={"gender": "female"}).json()["gender"] == "female"
    assert client.patch("/api/v1/users/me", json={"gender": "male"}).status_code == 409


def test_auto_migration_adds_missing_gender_column_once():
    engine = create_engine("sqlite://", poolclass=StaticPool)
    with engine.begin() as connection:
        connection.execute(text("CREATE TABLE users (user_id BLOB PRIMARY KEY, email VARCHAR(255))"))
    assert add_missing_columns(engine) == ["users.gender"]
    assert "gender" in {c["name"] for c in inspect(engine).get_columns("users")}
    assert add_missing_columns(engine) == []  # 두 번째는 아무것도 하지 않는다.
