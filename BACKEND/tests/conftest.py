import os
import re
import sys
from pathlib import Path
from urllib.parse import urlsplit

import pytest
from dotenv import dotenv_values
from fastapi.testclient import TestClient
from pydantic import TypeAdapter
from pwdlib import PasswordHash
from sqlalchemy import create_engine, event
from sqlalchemy.orm import Session
from sqlalchemy.pool import StaticPool

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
os.environ["EMAIL_CODE_SECRET"] = "integration-test-secret-isolated-from-real-service"
os.environ["AUTO_MIGRATE"] = "0"  # 테스트는 자기 DB를 쓴다(기본 엔진에 접속하지 않게).
# 관리자 로그인 2단계(이메일 인증번호)는 tests/test_admin_login_code.py에서만 켠다.
os.environ["ADMIN_LOGIN_EMAIL_CODE"] = "0"
# 학교 이메일 제한은 tests/test_school_email.py에서만 켠다(다른 테스트는 example.com 주소를 쓴다).
os.environ["ALLOWED_EMAIL_DOMAINS"] = ""

import models  # noqa: F401 -- register models or load environment
from database.base import Base
from database.connection import Create_db
from main import app
from Schemas.responses import RESPONSES
from models.devices import Devices
from models.state import State
from models.users import Users
from services.common import utcnow
from services.device_keys import hash_device_key

PASSWORD = "TestPassword-123!"
PASSWORD_HASH = PasswordHash.recommended().hash(PASSWORD)
DEVICE_KEY = "test-device-key"


@pytest.fixture(scope="session")
def test_engine():
    url = os.getenv("TEST_DATABASE_URL")
    if os.getenv("TEST_USE_MYSQL") == "1" and not url:
        url = dotenv_values(ROOT / ".local" / "test-database.env").get("TEST_DATABASE_URL")
        if not url:
            pytest.fail("Workspace test database is not configured.")
    if url:
        engine = create_engine(url, hide_parameters=True)
        if engine.url.database != "jhy_test" or engine.url.host not in {"localhost", "127.0.0.1"}:
            raise RuntimeError("Tests require the dedicated local jhy_test database.")
        Base.metadata.create_all(engine)
    else:
        engine = create_engine("sqlite://", poolclass=StaticPool, connect_args={"check_same_thread": False}, hide_parameters=True)
        @event.listens_for(engine, "connect")
        def sqlite_fk(connection, record):
            connection.isolation_level = None
            connection.execute("PRAGMA foreign_keys=ON")
        @event.listens_for(engine, "begin")
        def sqlite_begin(connection):
            connection.exec_driver_sql("BEGIN")
        Base.metadata.create_all(engine)
    yield engine
    engine.dispose()


@pytest.fixture
def db(test_engine):
    with test_engine.connect() as connection:
        transaction = connection.begin()
        session = Session(bind=connection, join_transaction_mode="create_savepoint", expire_on_commit=False)
        yield session
        session.close()
        transaction.rollback()


@pytest.fixture(autouse=True)
def fake_smtp(monkeypatch):
    messages = []
    class SMTP:
        def __init__(self, *args, **kwargs):
            pass
        def __enter__(self):
            return self
        def __exit__(self, *args):
            pass
        def login(self, *args):
            pass
        def send_message(self, message):
            messages.append(message)
    monkeypatch.setenv("GMAIL_ADDRESS", "sender@example.com")
    monkeypatch.setenv("GMAIL_APP_PASSWORD", "mock-smtp-password")
    for name in ("BREVO_API_KEY", "MAIL_FROM", "MAIL_FROM_NAME", "MAIL_RELAY_URL", "MAIL_RELAY_SECRET"):
        monkeypatch.delenv(name, raising=False)  # 기본은 SMTP 경로를 검사한다.
    monkeypatch.setenv("ADMIN_EMAILS", "admin@example.com")
    monkeypatch.setattr("auth.auth_email._verifications", {})
    monkeypatch.setattr("auth.auth_email.smtplib.SMTP_SSL", SMTP)
    return messages


@pytest.fixture
def client(db):
    def get_db():
        yield db
    app.dependency_overrides[Create_db] = get_db
    with TestClient(app) as client:
        checked_request = client.request

        def request(method, url, *args, **kwargs):
            response = checked_request(method, url, *args, **kwargs)
            check_documented_response(method, str(url), response)
            return response

        client.request = request
        yield client
    app.dependency_overrides.clear()


@pytest.fixture
def users(db):
    result = []
    for index, email in enumerate(("user@example.com", "second@example.com", "admin@example.com")):
        row = Users(email=email, password_hash=PASSWORD_HASH + "" if index == 0 else PasswordHash.recommended().hash(PASSWORD),
                    name="사용자" + str(index), number="111" + str(index))
        db.add(row)
        db.flush()
        result.append(row)
    db.commit()
    return result


@pytest.fixture
def device(db):
    row = Devices(device_id="dryer-01", device_name="1번 건조기", device_key_hash=hash_device_key(DEVICE_KEY))
    db.add(row)
    db.flush()
    db.add(State(device_id=row.device_id, state="not_used", updated_at=utcnow()))
    db.commit()
    return row


_RESPONSE_PATTERNS = sorted(
    ((method, re.compile("^" + re.sub(r"\{[^/]+\}", "[^/]+", path) + "$"), path.count("{"), TypeAdapter(kind))
     for (method, path), kind in RESPONSES.items()),
    key=lambda item: item[2])


def check_documented_response(method, url, response):
    """성공 응답이 /docs의 응답 형식(Schemas/responses.py)과 같은지 검사한다."""
    if not 200 <= response.status_code < 300:
        return
    path = urlsplit(url).path
    for pattern_method, pattern, _, adapter in _RESPONSE_PATTERNS:
        if pattern_method == method.upper() and pattern.match(path):
            adapter.validate_python(response.json())
            return


def login(client, email="user@example.com"):
    result = client.post("/api/v1/users/login", json={"email": email, "password": PASSWORD})
    assert result.status_code == 200, result.text
    return result


def telemetry(state="used", **extra):
    return {"state": state, "Vibration": state == "used", "Current": state == "used",
            "V_Data_before": [0, 0, 1], "V_Data_After": [1, 0, 1], "C_Data": "16.6", **extra}


def report(client, body, key=DEVICE_KEY, device_id="dryer-01"):
    headers = {"X-Device-Key": key} if key is not None else {}
    return client.patch("/api/v1/state/" + device_id, json=body, headers=headers)
