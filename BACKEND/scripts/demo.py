"""로컬 시연: 샘플 데이터를 넣고 건조기가 실제처럼 돌아가게 해서 시간 표시와 알림을 확인한다.

    python scripts/demo.py serve          # 시연 설정으로 로컬 API 서버 실행(http://127.0.0.1:8000)
    python scripts/demo.py seed           # 건조기 26대·시연 계정·샘플 공지·알림 이력·처음 상태
    python scripts/demo.py run            # 건조기가 돌고 끝나며 서버에 상태를 보낸다(Ctrl+C로 멈춤)
    python scripts/demo.py start 1-M3     # 남자 세탁실 1의 M3를 지금 돌린다
    python scripts/demo.py finish 1-M3    # 지금 멈춘다(사용 시간으로 서버가 완료·중단을 판정)
    python scripts/demo.py status         # 지금 상태 한눈에 보기

건조기 이름은 앱 지도와 같다: 1-M3 = 남자 세탁실 1의 M3, 2-M5 = 남자 세탁실 2의 M5.
시연 계정: demo@dsm.hs.kr(학생), admin@dsm.hs.kr(관리자), 비밀번호 demo1234 (--password로 바꿈).

serve는 '건조 완료' 기준을 RUN_COMPLETE_MINUTES=3분으로 줄여 실행한다(실제 기준은 40분).
3분 넘게 돌고 멈추면 '건조 완료', 그 전에 멈추면 '작동 중단'으로 판정해 알림을 남긴다.
휴대폰 푸시(FCM)는 Firebase 키가 있어야 해서 로컬에서는 가지 않는다. 앱이 서버를 주기적으로 읽어
화면 위 배너와 알림 탭으로 보여 준다.

기본은 로컬 전용이다: .env.local의 로컬 MySQL(127.0.0.1)과 http://127.0.0.1:8000만 쓴다.

학교 서버 모드(--server): 서버의 BACKEND 폴더에서 서버 .env로 실행한다.
    python scripts/demo.py --server seed --yes     # 시연 계정·[시연] 공지·알림 이력·건조기 상태
    python scripts/demo.py --server run            # 건조기 흉내(Ctrl+C로 멈춤). 실제 푸시(FCM)도 간다
    python scripts/demo.py --server clear --yes    # 시연 계정과 [시연] 공지만 지운다
  - 장치 키를 새로 만들지 않는다(실제 센서의 키가 바뀌면 센서가 끊긴다).
  - HTTP 대신 서버 코드(apply_device_state)를 이 프로세스에서 직접 불러 상태를 바꾼다.
    완료 기준 3분은 이 스크립트가 바꾸는 건조기에만 적용되고, 서버 API와 실제 센서는 그대로 40분이다.
  - 관리자 계정은 만들지 않는다. 공지 작성자는 서버 ADMIN_EMAILS에 있는 기존 관리자다.
  - 시연 학생: demo@dsm.hs.kr / 비밀번호 demo1234. 배포 전에는 reset_users.py로 계정을 지운다.
"""

import argparse
import json
import os
import random
import subprocess
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime, timedelta, timezone
from pathlib import Path
from uuid import uuid4

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
LOCAL_ENV = ROOT / ".env.local"
# --server면 서버 .env(앱과 같은 설정)를 쓰고, 아니면 로컬 전용 .env.local을 쓴다.
SERVER = "--server" in sys.argv[1:]
if not SERVER:
    if not LOCAL_ENV.is_file():
        raise SystemExit("BACKEND/.env.local이 없습니다. 먼저 python scripts/local_mysql.py setup을 실행하세요.")
    os.environ["JHY_ENV_FILE"] = str(LOCAL_ENV)

from pwdlib import PasswordHash  # noqa: E402
from sqlalchemy import delete, select  # noqa: E402

from database.connection import SessionLocal, engine  # noqa: E402
from models.devices import Devices  # noqa: E402
from models.notice import Notice  # noqa: E402
from models.notification import Notification  # noqa: E402
from models.state import State  # noqa: E402
from models.state_log import State_log  # noqa: E402
from models.subscribe import Subscribe  # noqa: E402
from models.subscribe_log import Subscribe_log  # noqa: E402
from models.users import Users  # noqa: E402
from config import admin_emails  # noqa: E402
from Schemas.senser_schema import Device_State  # noqa: E402
from services.common import utcnow  # noqa: E402
from services.device_keys import issue_device_key  # noqa: E402
from services.devices import FINISHED_STATES, apply_device_state  # noqa: E402
from services.dryer_layout import APP_NAMES, DRYERS  # noqa: E402
from services.push import notify_run_end, run_end_message  # noqa: E402

API = "http://127.0.0.1:8000"
KEYS_FILE = ROOT / ".local" / "demo-keys.json"
COMPLETE_MINUTES = 3
STUDENT = ("demo@dsm.hs.kr", "시연학생", "9901", "male")
ADMIN = ("admin@dsm.hs.kr", "시연관리자", "9902", None)
# 보고를 보내지 않는 자리(점검 중·센서 오류). serve가 DEMO_DEVICE_IDS로 넣어 '통신 오류'로 보이지 않게 한다.
UNAVAILABLE = "1-M9"
SENSOR_ERROR = "1-M12"
KST = timezone(timedelta(hours=9))
NOTICE_PREFIX = "[시연]"


# ── 안전장치 ─────────────────────────────────────────────────────────────

def require_local_database() -> None:
    """--server가 없으면 로컬 DB에만 쓴다. --server면 어느 DB인지 먼저 보여 준다."""
    host = engine.url.host or ""
    if SERVER:
        print(f"학교 서버 모드 · DB: {engine.url.render_as_string(hide_password=True)}")
        # 이 스크립트가 직접 바꾸는 건조기만 시연 기준(3분)으로 판정한다. 서버 API는 그대로 40분.
        os.environ["RUN_COMPLETE_MINUTES"] = str(COMPLETE_MINUTES)
        return
    if host not in {"127.0.0.1", "localhost"}:
        raise SystemExit(f"로컬 DB가 아닙니다({host}). 학교 서버에 넣으려면 --server를 붙이세요.")


def require_yes(args, what: str) -> None:
    if SERVER and not getattr(args, "yes", False):
        raise SystemExit(f"학교 서버 DB에 {what}. 확인했으면 --yes를 붙여 다시 실행하세요.")


def server_admin(db) -> Users:
    """학교 서버의 공지 작성자: ADMIN_EMAILS에 있고 DB에 있는 첫 관리자."""
    admins = sorted(admin_emails())
    for email in admins:
        user = db.scalar(select(Users).where(Users.email == email))
        if user is not None:
            return user
    raise SystemExit("서버 ADMIN_EMAILS의 관리자 계정이 DB에 없습니다. 관리자 계정으로 먼저 가입해 주세요.")


# ── 앱 지도 이름(1-M3) ↔ 장치 ID ─────────────────────────────────────────

# 앱 지도 이름(services/dryer_layout.APP_NAMES)을 1-M3처럼 짧게 쓴다.
LABELS = {f"{room_name[-1]}-{name.replace('-', '')}": device_id
          for device_id, (room_name, name) in APP_NAMES.items()}
DEVICE_LABEL = {device_id: label for label, device_id in LABELS.items()}


def device_id_of(name: str) -> str:
    name = name.strip().upper().replace("M-", "M")
    if name.lower() in DEVICE_LABEL:
        return name.lower()
    if name in LABELS:
        return LABELS[name]
    raise SystemExit(f"건조기 '{name}'을(를) 모릅니다. 예) 1-M3, 2-M5 (남자 세탁실 1·2의 M 번호)")


def label(device_id: str) -> str:
    return f"{DEVICE_LABEL.get(device_id, device_id)}({device_id})"


def kst(value: datetime | None) -> str:
    if value is None:
        return "-"
    return value.replace(tzinfo=timezone.utc).astimezone(KST).strftime("%m-%d %H:%M:%S")


def now_kst() -> str:
    return datetime.now(KST).strftime("%H:%M:%S")


# ── seed ─────────────────────────────────────────────────────────────────

def upsert_user(db, email, name, number, gender, password) -> Users:
    user = db.scalar(select(Users).where(Users.email == email))
    if user is None:
        clash = db.scalar(select(Users).where(Users.number == number))
        if clash is not None:
            raise SystemExit(f"학번 {number}을(를) 다른 계정({clash.email})이 쓰고 있습니다.")
        user = Users(email=email, name=name, number=number, gender=gender, password_hash="")
        db.add(user)
    user.name, user.gender = name, gender
    user.password_hash = PasswordHash.recommended().hash(password)
    user.failed_login_count, user.locked_until = 0, None
    db.flush()
    return user


def seed(args) -> None:
    require_local_database()
    require_yes(args, "시연 계정·[시연] 공지를 넣고 건조기 26대의 상태와 기록을 시연용으로 바꿉니다")
    now = utcnow()
    keys: dict[str, str] = {}
    with SessionLocal.begin() as db:
        # 1) 건조기 26대(앱 지도와 같은 배치)와 시연용 장치 키
        existing = {d.device_id: d for d in db.scalars(select(Devices))}
        for spot in DRYERS:
            device = existing.get(spot.device_id)
            if device is None:
                device = Devices(device_id=spot.device_id, device_name=spot.name)
                db.add(device)
            if not SERVER:  # 학교 서버에서는 실제 센서의 키를 바꾸지 않는다.
                keys[spot.device_id] = issue_device_key(device)
        db.flush()
        real = real_sensors(db)  # 실제 ESP32가 보내는 건조기는 상태·기록을 그대로 둔다.
        ids = [spot.device_id for spot in DRYERS if spot.device_id not in real]

        # 2) 시연 계정
        student = upsert_user(db, *STUDENT, args.password)
        admin = server_admin(db) if SERVER else upsert_user(db, *ADMIN, args.password)
        admin_email = admin.email

        # 3) 건조기 기록을 비우고 처음 상태를 만든다(로컬 DB의 시연 건조기만).
        db.execute(delete(Subscribe).where(Subscribe.device_id.in_(ids)))
        db.execute(delete(Subscribe_log).where(Subscribe_log.device_id.in_(ids)))
        db.execute(delete(State_log).where(State_log.device_id.in_(ids)))
        db.execute(delete(Notification).where(Notification.user_id.in_([student.user_id, admin.user_id])))
        db.execute(delete(State).where(State.device_id.in_(ids)))
        db.flush()

        def log(device_id, state, at):
            if device_id not in real:
                db.add(State_log(device_id=device_id, state=state, created_at=at))

        def place(name, state, at, **extra):
            device_id = LABELS[name]
            if device_id in real:
                return
            db.add(State(device_id=device_id, state=state, updated_at=at, last_seen_at=now, **extra))

        minutes = lambda m: now - timedelta(minutes=m)  # noqa: E731
        running = {"1-M1": 2.5, "1-M2": 1, "1-M6": 0.5, "2-M2": 2, "2-M5": 4, "2-M7": 0.2}
        for name, started in running.items():
            log(LABELS[name], "not_used", minutes(started + 60))
            log(LABELS[name], "used", minutes(started))
            place(name, "used", minutes(started))
        # 끝난 지 얼마 안 된 건조기(완료·중단 판정 결과가 남아 있다)
        log(LABELS["1-M3"], "used", minutes(55))
        log(LABELS["1-M3"], "completed", minutes(10))
        place("1-M3", "completed", minutes(10))
        log(LABELS["1-M4"], "used", minutes(42))
        log(LABELS["1-M4"], "stopped", minutes(30))
        place("1-M4", "stopped", minutes(30))
        place(UNAVAILABLE, "not_used", minutes(120), unavailable=True, unavailable_reason="문이 잘 닫히지 않아 점검 중")
        place(SENSOR_ERROR, "error", minutes(15), sensor_error="센서 오류")
        placed = set(running) | {"1-M3", "1-M4", UNAVAILABLE, SENSOR_ERROR}
        for name in LABELS:
            if name not in placed:
                place(name, "not_used", minutes(random.randint(20, 600)))

        # 4) 시연 학생이 곧 끝날 건조기(1-M6)를 미리 신청해 둔다 → run이 끝내면 알림이 온다.
        db.add(Subscribe(user_id=student.user_id, device_id=LABELS["1-M6"]))
        db.add(Subscribe_log(user_id=student.user_id, device_id=LABELS["1-M6"], state="subscribed",
                             created_at=minutes(0.4)))

        # 5) 알림 탭에 보일 지난 알림(받은 시각이 다양하도록)
        for name, state, ago, read in (("1-M3", "completed", 10, False), ("1-M4", "stopped", 30, False),
                                       ("2-M1", "completed", 60 * 26, True)):
            title, body = run_end_message(state, LABELS[name], db.get(Devices, LABELS[name]).device_name)
            db.add(Notification(id=uuid4().bytes, user_id=student.user_id, device_id=LABELS[name], type="run_end",
                                state=state, title=title, body=body, created_at=minutes(ago),
                                read_at=None if not read else minutes(ago - 5)))

        # 6) 샘플 공지(시간 표시 확인용: 방금·몇 시간 전·며칠 전, 수정한 공지)
        db.execute(delete(Notice).where(Notice.title.startswith(NOTICE_PREFIX)))
        for title, content, pinned, ago, edited in (
            ("[시연] 이번 주 건조기 점검 안내", "12월 10일 오전 9시부터 12시까지 남자 세탁실 1의 건조기를 점검합니다.\n\n"
             "점검 중에는 해당 건조기를 쓸 수 없어요. 미리 세탁물을 찾아가 주세요.", True, 5, None),
            ("[시연] 건조가 끝나면 빨리 꺼내 주세요", "다음 사람이 기다리고 있어요. 알림을 받으면 10분 안에 꺼내 주세요.",
             False, 60 * 3, 30),
            ("[시연] 앱 사용 방법", "지도에서 건조기를 누르고 '알림 신청'을 하면 건조가 끝났을 때 알려 드려요.",
             False, 60 * 24 * 2, None),
            ("[시연] 지난달 세탁실 이용 통계", "가장 붐비는 시간은 저녁 9시~11시였어요.", False, 60 * 24 * 10, None),
        ):
            created = minutes(ago)
            db.add(Notice(author_id=admin.user_id, title=title, content=content, pinned=pinned, created_at=created,
                          updated_at=minutes(edited) if edited is not None else created))

    if not SERVER:
        KEYS_FILE.parent.mkdir(exist_ok=True)
        KEYS_FILE.write_text(json.dumps(keys, indent=1), encoding="utf-8")
    print("시연 데이터를 넣었어요.")
    admin_text = f"공지 작성자 {admin_email}" if SERVER else f"{ADMIN[0]} (관리자)"
    print(f"  계정: {STUDENT[0]} (학생, 남자) / {admin_text}  비밀번호: {args.password}")
    print("  돌아가는 중: " + ", ".join(sorted(running)))
    print("  끝남: 1-M3 건조 완료(10분 전), 1-M4 작동 중단(30분 전)")
    print(f"  점검 중: {UNAVAILABLE}, 센서 오류: {SENSOR_ERROR}")
    if real:
        print("  실제 센서(장치 키 있음)는 그대로 뒀어요: " + ", ".join(label(d) for d in sorted(real)))
    print("  시연 학생이 1-M6에 알림을 신청해 두었어요. run을 켜면 약 3~4분 뒤 '건조 완료' 알림이 와요.")
    if not SERVER:
        print(f"  장치 키: {KEYS_FILE.relative_to(ROOT)} (로컬 전용, git에 들어가지 않음)")


# ── 서버에 장치 상태 보내기(ESP32 흉내) ───────────────────────────────────

def real_sensors(db) -> set[str]:
    """학교 서버에서 장치 키가 있는 건조기 = 실제 ESP32가 붙은 건조기. 시연 스크립트는 상태를 건드리지 않는다."""
    if not SERVER:
        return set()
    return set(db.scalars(select(Devices.device_id).where(Devices.device_key_hash.is_not(None))))


def load_keys() -> dict[str, str]:
    if SERVER:  # 서버 모드는 키 없이 서버 코드를 직접 부른다. 건조기 목록만 쓰고, 실제 센서는 뺀다.
        with SessionLocal() as db:
            real = real_sensors(db)
        if real:
            print("실제 센서가 붙은 건조기는 건드리지 않아요: " + ", ".join(label(d) for d in sorted(real)))
        return {spot.device_id: "" for spot in DRYERS if spot.device_id not in real}
    if not KEYS_FILE.is_file():
        raise SystemExit("장치 키가 없습니다. 먼저 python scripts/demo.py seed를 실행하세요.")
    return json.loads(KEYS_FILE.read_text(encoding="utf-8"))


def report(keys: dict[str, str], device_id: str, state: str) -> str:
    running = state == "used"
    body = {"state": state, "Vibration": running, "V_data_before": [0.0, 0.0, 0.0],
            "V_data_after": [0.4, 0.3, 0.5] if running else [0.0, 0.0, 0.0], "Current": running,
            "C_data": "5.2" if running else "0.0", "device_id": device_id}
    if SERVER:
        return report_in_process(device_id, body)
    request = urllib.request.Request(f"{API}/api/v1/state/{device_id}", data=json.dumps(body).encode(),
                                     method="PATCH", headers={"Content-Type": "application/json",
                                                              "X-Device-Key": keys[device_id]})
    try:
        with urllib.request.urlopen(request, timeout=10) as response:
            return json.loads(response.read())["data"]["state"]
    except urllib.error.URLError as error:
        raise SystemExit(f"로컬 서버({API})에 보내지 못했어요: {error}. 먼저 python scripts/demo.py serve를 켜 두세요.")


def report_in_process(device_id: str, body: dict) -> str:
    """서버 API(update_state)와 같은 일을 이 프로세스에서 한다: 상태 저장·판정, 끝나면 신청자에게 푸시."""
    released: list[tuple[bytes, bytes | None]] = []
    with SessionLocal() as db:
        device = db.get(Devices, device_id)
        if device is None:
            raise SystemExit(f"서버 DB에 건조기 {device_id}가 없습니다. 먼저 --server seed를 실행하세요.")
        name = device.device_name
        state = apply_device_state(db, device_id, Device_State(**body), released)
    if state in FINISHED_STATES and released:
        notify_run_end(device_id, name, state, released)
    return state


def snapshot() -> dict[str, State]:
    with SessionLocal() as db:
        rows = {row.device_id: row for row in db.scalars(select(State))}
        for row in rows.values():
            db.expunge(row)
        return rows


def subscribers(device_id: str) -> int:
    with SessionLocal() as db:
        return len(db.scalars(select(Subscribe).where(Subscribe.device_id == device_id)).all())


def finish_message(device_id: str, judged: str, waiting: int) -> str:
    verdict = {"completed": "건조 완료", "stopped": "작동 중단"}.get(judged, judged)
    tail = f" → 신청한 {waiting}명에게 알림" if waiting and judged in {"completed", "stopped"} else ""
    return f"[{now_kst()}] {label(device_id)} 멈춤 → 서버 판정: {verdict}{tail}"


def start_one(args) -> None:
    require_local_database()
    device_id = device_id_of(args.name)
    print(f"[{now_kst()}] {label(device_id)} 돌리기 시작 → 서버 상태: {report(load_keys(), device_id, 'used')}")


def finish_one(args) -> None:
    require_local_database()
    device_id = device_id_of(args.name)
    waiting = subscribers(device_id)
    print(finish_message(device_id, report(load_keys(), device_id, "not_used"), waiting))


def run(args) -> None:
    """건조기 흉내: 주기마다 모든 건조기가 상태를 보내고(통신 정상), 돌던 건조기는 정한 시간이 되면 멈추고,
    쉬던 건조기는 가끔 새로 돈다. 대부분은 기준(3분)을 넘겨 '건조 완료', 일부는 일찍 멈춰 '작동 중단'."""
    require_local_database()
    if SERVER:  # 이 프로세스에서 판정할 때만 쓰는 기준(서버 API는 그대로).
        os.environ["RUN_COMPLETE_MINUTES"] = str(args.complete_minutes)
    keys = load_keys()
    skip = {LABELS[UNAVAILABLE], LABELS[SENSOR_ERROR]}
    complete = timedelta(minutes=args.complete_minutes)
    ends: dict[str, datetime] = {}

    def plan(started: datetime) -> datetime:
        if random.random() < 0.25:  # 일찍 멈춤 → 작동 중단
            return started + complete * random.uniform(0.3, 0.7)
        return started + complete + timedelta(seconds=random.randint(10, 90))

    for device_id, row in snapshot().items():
        if device_id in keys and device_id not in skip and row.state == "used":
            ends[device_id] = plan(row.updated_at)
    if LABELS["1-M6"] in ends:  # 시연 학생이 신청한 건조기는 꼭 '건조 완료'로 끝난다.
        ends[LABELS["1-M6"]] = snapshot()[LABELS["1-M6"]].updated_at + complete + timedelta(seconds=20)
    # seed 뒤 한참 있다 켜면 예정 시각이 이미 지나 한꺼번에 끝난다. 지난 것은 앞으로 몇 분에 나눠 끝낸다.
    started_at = utcnow()
    overdue = sorted((d for d, end in ends.items() if end <= started_at), key=lambda d: ends[d])
    for i, device_id in enumerate(overdue):
        ends[device_id] = started_at + timedelta(seconds=30 + 40 * i)
    print(f"[{now_kst()}] 시작: 건조기 {len(keys) - len(skip)}대가 {args.interval}초마다 상태를 보냅니다. "
          f"돌고 있는 건조기 {len(ends)}대. Ctrl+C로 멈춥니다.")
    for device_id, end in sorted(ends.items(), key=lambda item: item[1]):
        print(f"    {label(device_id)} 예정 종료 {kst(end)}")
    try:
        while True:
            now = utcnow()
            states = snapshot()
            for device_id in keys:
                if device_id in skip:
                    # 서버에는 DEMO_DEVICE_IDS가 없으니, 점검 중·센서 오류 자리도 보고를 보내 '통신 오류'로 보이지 않게 한다.
                    if SERVER:
                        report(keys, device_id, "error" if device_id == LABELS[SENSOR_ERROR] else "not_used")
                    continue
                if device_id in ends and now >= ends[device_id]:
                    waiting = subscribers(device_id)
                    print(finish_message(device_id, report(keys, device_id, "not_used"), waiting))
                    del ends[device_id]
                elif device_id in ends:
                    report(keys, device_id, "used")
                elif len(ends) < args.max_running and random.random() < args.start_chance:
                    report(keys, device_id, "used")
                    ends[device_id] = plan(now)
                    print(f"[{now_kst()}] {label(device_id)} 돌기 시작 (예정 종료 {kst(ends[device_id])})")
                else:
                    current = states.get(device_id)
                    report(keys, device_id, "not_used" if current is None or current.state != "used" else "used")
            time.sleep(args.interval)
    except KeyboardInterrupt:
        print(f"\n[{now_kst()}] 멈췄어요. 건조기 상태는 마지막 그대로 남아요.")


def status(_args) -> None:
    require_local_database()
    states = snapshot()
    now = utcnow()
    for name, device_id in LABELS.items():
        row = states.get(device_id)
        if row is None:
            print(f"{name:6} {device_id:16} (상태 없음)")
            continue
        flags = " 점검 중" if row.unavailable else ""
        flags += f" {row.sensor_error}" if row.sensor_error else ""
        seen = f"{int((now - row.last_seen_at).total_seconds())}초 전 보고" if row.last_seen_at else "보고 없음"
        print(f"{name:6} {device_id:16} {row.state:10} 바뀐 시각 {kst(row.updated_at)} · {seen}{flags}")


def clear(args) -> None:
    """시연 학생 계정과 [시연] 공지를 지운다(다른 계정과 건조기 기록은 그대로)."""
    require_local_database()
    require_yes(args, "시연 학생 계정과 [시연] 공지를 지웁니다")
    from scripts.reset_users import USER_TABLES
    with SessionLocal.begin() as db:
        notices = db.execute(delete(Notice).where(Notice.title.startswith(NOTICE_PREFIX))).rowcount
        student = db.scalar(select(Users).where(Users.email == STUDENT[0]))
        if student is not None:
            for table in USER_TABLES:
                db.execute(delete(table).where(table.user_id == student.user_id))
            db.delete(student)
    print(f"[시연] 공지 {notices}개" + (f", 시연 계정 {STUDENT[0]}" if student else "") + "을(를) 지웠어요.")


def serve(args) -> None:
    """시연 설정으로 로컬 API 서버를 켠다(127.0.0.1만, 에뮬레이터는 10.0.2.2:8000으로 접속)."""
    if SERVER:
        raise SystemExit("serve는 로컬 전용입니다. 학교 서버는 원래 돌던 서버를 그대로 씁니다.")
    env = dict(os.environ)
    env.update({
        "JHY_ENV_FILE": str(LOCAL_ENV),
        "RUN_COMPLETE_MINUTES": str(args.complete_minutes),
        "DEMO_DEVICE_IDS": ",".join(LABELS[name] for name in (UNAVAILABLE, SENSOR_ERROR)),
        "ADMIN_EMAILS": ADMIN[0],
        "DEVICE_STALE_SECONDS": "120",
    })
    print(f"로컬 시연 서버: {API} (건조 완료 기준 {args.complete_minutes}분, 관리자 {ADMIN[0]})")
    print("에뮬레이터 앱은 --dart-define=API_BASE_URL=http://10.0.2.2:8000 으로 빌드해 접속합니다.")
    subprocess.run([sys.executable, "-m", "uvicorn", "main:app", "--host", "127.0.0.1", "--port", "8000",
                    "--workers", "1"], cwd=ROOT, env=env, check=False)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--server", action="store_true", help="학교 서버 모드(서버 .env의 DB에 쓴다)")
    actions = parser.add_subparsers(dest="action", required=True)
    serve_parser = actions.add_parser("serve", help="시연 설정으로 로컬 API 서버 실행")
    serve_parser.add_argument("--complete-minutes", type=int, default=COMPLETE_MINUTES)
    seed_parser = actions.add_parser("seed", help="샘플 데이터 넣기(다시 실행하면 처음 상태로)")
    seed_parser.add_argument("--password", default="demo1234")
    seed_parser.add_argument("--yes", action="store_true", help="학교 서버 모드에서 실제로 넣기")
    clear_parser = actions.add_parser("clear", help="시연 계정과 [시연] 공지 지우기")
    clear_parser.add_argument("--yes", action="store_true", help="학교 서버 모드에서 실제로 지우기")
    run_parser = actions.add_parser("run", help="건조기 흉내 내기")
    run_parser.add_argument("--interval", type=int, default=15, help="보고 주기(초)")
    run_parser.add_argument("--complete-minutes", type=float, default=COMPLETE_MINUTES)
    run_parser.add_argument("--max-running", type=int, default=7)
    run_parser.add_argument("--start-chance", type=float, default=0.02)
    for name in ("start", "finish"):
        one = actions.add_parser(name, help=f"건조기 하나 {'돌리기' if name == 'start' else '멈추기'}")
        one.add_argument("name", help="예) 1-M3")
    actions.add_parser("status", help="지금 상태 보기")
    args = parser.parse_args()
    {"serve": serve, "seed": seed, "run": run, "start": start_one, "finish": finish_one, "status": status,
     "clear": clear}[
        args.action](args)


if __name__ == "__main__":
    main()
