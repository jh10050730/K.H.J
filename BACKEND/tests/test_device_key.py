"""ESP32 상태 전송 API(PATCH /api/v1/state/{device_id})의 장치 인증키(X-Device-Key)."""
import subprocess
import sys
from pathlib import Path

import pytest
from conftest import DEVICE_KEY, login, report, telemetry
from sqlalchemy import func, select

from models.devices import Devices
from models.state import State
from models.state_log import State_log
from services.device_keys import hash_device_key

DENIED = "유효한 장치 인증키가 필요합니다."


@pytest.mark.parametrize("key", [None, "", "wrong-key", DEVICE_KEY + "x", DEVICE_KEY.upper()])
def test_state_update_rejects_missing_or_wrong_key(client, device, db, key):
    response = report(client, telemetry(), key=key)
    assert response.status_code == 401
    assert response.json()["detail"] == DENIED
    # 거부된 요청은 상태도 기록도 바꾸지 않는다.
    assert db.get(State, "dryer-01").state == "not_used"
    assert db.scalar(select(func.count()).select_from(State_log)) == 0


def test_state_update_accepts_correct_key(client, device, db):
    response = report(client, telemetry())
    assert response.status_code == 200
    assert db.get(State, "dryer-01").state == "used"


def test_key_belongs_to_one_device(client, device, db):
    db.add(Devices(device_id="dryer-02", device_name="2번 건조기", device_key_hash=hash_device_key("other-key")))
    db.add(State(device_id="dryer-02", state="not_used", updated_at=db.get(State, "dryer-01").updated_at))
    db.commit()
    assert report(client, telemetry(), key="other-key").status_code == 401  # 2번 키로 1번을 바꿀 수 없다.
    assert report(client, telemetry(), key=DEVICE_KEY, device_id="dryer-02").status_code == 401
    assert report(client, telemetry(), key="other-key", device_id="dryer-02").status_code == 200


def test_device_without_issued_key_is_rejected(client, db):
    db.add(Devices(device_id="legacy", device_name="키 없는 건조기"))
    db.commit()
    for key in (None, "", "anything"):
        assert report(client, telemetry(), key=key, device_id="legacy").status_code == 401


def test_unknown_device_is_404_and_bad_body_is_still_validated(client, device):
    assert report(client, telemetry(), device_id="missing").status_code == 404
    assert report(client, telemetry(state="invalid")).status_code == 422


def test_key_is_stored_only_as_hash(device, db):
    stored = db.get(Devices, "dryer-01").device_key_hash
    assert stored == hash_device_key(DEVICE_KEY)
    assert DEVICE_KEY not in stored and len(stored) == 64


def test_device_reads_never_expose_the_key(client, device, users):
    login(client, "admin@example.com")
    for url in ("/api/v1/devices", "/api/v1/devices/dryer-01", "/api/v1/admin/devices",
                "/api/v1/admin/devices/dryer-01", "/api/v1/state/all", "/api/v1/state/dryer-01"):
        body = client.get(url).text
        assert "device_key" not in body and hash_device_key(DEVICE_KEY) not in body, url


def test_admin_rotates_key_and_old_key_stops_working(client, device, users, db):
    login(client, "admin@example.com")
    response = client.post("/api/v1/admin/devices/dryer-01/key")
    assert response.status_code == 200
    assert response.headers["Cache-Control"] == "no-store"
    new_key = response.json()["device_key"]
    assert len(new_key) >= 40 and new_key != DEVICE_KEY
    assert db.get(Devices, "dryer-01").device_key_hash == hash_device_key(new_key)

    assert report(client, telemetry(), key=DEVICE_KEY).status_code == 401
    assert report(client, telemetry(), key=new_key).status_code == 200
    # 다시 발급할 때마다 다른 키가 나온다.
    again = client.post("/api/v1/admin/devices/dryer-01/key").json()["device_key"]
    assert again != new_key


def test_admin_can_issue_key_for_device_without_one(client, users, db):
    db.add(Devices(device_id="legacy", device_name="키 없는 건조기"))
    db.commit()
    login(client, "admin@example.com")
    key = client.post("/api/v1/admin/devices/legacy/key").json()["device_key"]
    assert report(client, telemetry(), key=key, device_id="legacy").status_code == 200


def test_only_admin_can_issue_keys(client, device, users):
    assert client.post("/api/v1/admin/devices/dryer-01/key").status_code == 401
    login(client)
    assert client.post("/api/v1/admin/devices/dryer-01/key").status_code == 403
    client.cookies.clear()
    login(client, "admin@example.com")
    assert client.post("/api/v1/admin/devices/missing/key").status_code == 404


def test_device_key_is_documented_in_openapi(client):
    schema = client.get("/openapi.json").json()
    assert schema["components"]["securitySchemes"]["DeviceKey"] == {
        "type": "apiKey", "in": "header", "name": "X-Device-Key"}


def test_manage_script_issues_key(tmp_path):
    """scripts/manage.py add-device / rotate-key를 별도 SQLite DB로 실제 실행한다."""
    root = Path(__file__).resolve().parents[1]
    url = "sqlite:///" + (tmp_path / "manage.db").as_posix()
    setup = ("import sys; sys.path.insert(0, sys.argv[1]); import models; from sqlalchemy import create_engine; "
             "from database.base import Base; Base.metadata.create_all(create_engine(sys.argv[2]))")
    env = {"DATABASE_URL": url, "JHY_ENV_FILE": str(tmp_path / "none.env"), "SYSTEMROOT": "C:\\Windows", "PATH": ""}
    subprocess.run([sys.executable, "-c", setup, str(root), url], check=True, env=env, cwd=tmp_path)

    def manage(*args):
        return subprocess.run([sys.executable, str(root / "scripts" / "manage.py"), *args],
                              capture_output=True, text=True, encoding="utf-8", env=env, cwd=tmp_path)

    added = manage("add-device", "dryer-09", "9번 건조기")
    assert added.returncode == 0, added.stderr
    first_key = added.stdout.strip().splitlines()[-1]
    rotated = manage("rotate-key", "dryer-09")
    assert rotated.returncode == 0, rotated.stderr
    second_key = rotated.stdout.strip().splitlines()[-1]
    assert first_key != second_key and len(second_key) >= 40
    assert manage("rotate-key", "missing").returncode != 0
    assert manage("add-device", "dryer-09", "중복").returncode != 0


def test_manage_script_creates_an_account_that_can_log_in(tmp_path, client):
    """scripts/manage.py add-user: 메일 인증 없이 첫 관리자 계정을 만든다(비밀번호는 argon2로 저장)."""
    from pwdlib import PasswordHash
    from sqlalchemy import create_engine, select
    from models.users import Users

    root = Path(__file__).resolve().parents[1]
    url = "sqlite:///" + (tmp_path / "users.db").as_posix()
    setup = ("import sys; sys.path.insert(0, sys.argv[1]); import models; from sqlalchemy import create_engine; "
             "from database.base import Base; Base.metadata.create_all(create_engine(sys.argv[2]))")
    env = {"DATABASE_URL": url, "JHY_ENV_FILE": str(tmp_path / "none.env"), "SYSTEMROOT": "C:\\Windows",
           "PATH": "", "ADMIN_EMAILS": "boss@example.com"}
    subprocess.run([sys.executable, "-c", setup, str(root), url], check=True, env=env, cwd=tmp_path)

    def add_user(*args, password="AdminPass-123"):
        return subprocess.run([sys.executable, str(root / "scripts" / "manage.py"), "add-user", *args],
                              input=password + "\n", capture_output=True, text=True, encoding="utf-8",
                              env=env, cwd=tmp_path)

    made = add_user("Boss@Example.com", "관리자", "0001")
    assert made.returncode == 0, made.stderr
    assert "This account is an admin." in made.stdout
    assert add_user("boss@example.com", "다시", "0002").returncode != 0      # 같은 이메일
    assert add_user("other@example.com", "다른", "0001").returncode != 0     # 같은 학번
    assert add_user("short@example.com", "짧음", "0003", password="short").returncode != 0
    with create_engine(url).connect() as connection:
        row = connection.execute(select(Users.password_hash, Users.email)).one()
    assert row.email == "boss@example.com"
    assert PasswordHash.recommended().verify("AdminPass-123", row.password_hash)


def test_manage_script_registers_the_dryer_layout_without_keys(tmp_path):
    """add-layout은 배치도의 건조기 26대(1세탁실 12, 2세탁실 14)를 키 없이 등록하고, 다시 실행해도 그대로다."""
    from services.dryer_layout import DRYERS
    assert len(DRYERS) == 26
    assert sum(d.room == 1 for d in DRYERS) == 12 and sum(d.room == 2 for d in DRYERS) == 14
    assert len({d.device_id for d in DRYERS}) == 26 and len({d.name for d in DRYERS}) == 26
    assert all(len(d.device_id) <= 24 and len(d.name) <= 24 for d in DRYERS)
    assert DRYERS[0].device_id == "r1-left-1f-01" and DRYERS[0].name == "1세탁실 왼쪽 1층 1번"

    root = Path(__file__).resolve().parents[1]
    url = "sqlite:///" + (tmp_path / "layout.db").as_posix()
    setup = ("import sys; sys.path.insert(0, sys.argv[1]); import models; from sqlalchemy import create_engine; "
             "from database.base import Base; Base.metadata.create_all(create_engine(sys.argv[2]))")
    env = {"DATABASE_URL": url, "JHY_ENV_FILE": str(tmp_path / "none.env"), "SYSTEMROOT": r"C:\Windows", "PATH": "",
           "PYTHONIOENCODING": "utf-8"}
    subprocess.run([sys.executable, "-c", setup, str(root), url], check=True, env=env, cwd=tmp_path)

    def manage(*args):
        return subprocess.run([sys.executable, str(root / "scripts" / "manage.py"), *args],
                              capture_output=True, text=True, encoding="utf-8", env=env, cwd=tmp_path)

    dry = manage("add-layout", "--dry-run")
    assert dry.returncode == 0, dry.stderr
    assert "would add 26" in dry.stdout
    first = manage("add-layout")
    assert first.returncode == 0, first.stderr
    assert "added 26, already registered 0" in first.stdout
    again = manage("add-layout")
    assert "added 0, already registered 26" in again.stdout

    from sqlalchemy import create_engine, text
    with create_engine(url).connect() as connection:
        rows = connection.execute(text("SELECT device_id, device_key_hash FROM devices")).all()
        states = connection.execute(text("SELECT count(*) FROM state WHERE state = 'not_used'")).scalar()
    assert len(rows) == 26 and all(key is None for _, key in rows)  # 키는 ESP32 연결 때 발급
    assert states == 26
