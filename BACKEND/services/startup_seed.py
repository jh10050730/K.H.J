"""서버가 시작할 때 건조기 배치와 ESP32 키를 DB에 맞춰 넣는다(셸이 없는 Render 같은 곳을 위해).

- SEED_LAYOUT=1: services/dryer_layout.py의 건조기 중 없는 것만 등록한다(`manage.py add-layout`과 같음).
- DEVICE_KEYS="r1-left-1f-01=<키>,…": 적힌 장치의 키를 그 값으로 맞춘다. DB에는 해시만 저장한다.
  ESP32에 이미 넣은 키를 그대로 쓰게 해서, 서버를 옮겨도 펌웨어를 다시 굽지 않아도 된다.

둘 다 비어 있으면 아무것도 하지 않는다. 이미 있는 장치·같은 키는 건드리지 않는다.
"""

import logging
import os

from sqlalchemy import select
from sqlalchemy.engine import Engine
from sqlalchemy.orm import Session

from models.devices import Devices
from models.state import State
from services.common import utcnow
from services.device_keys import hash_device_key
from services.dryer_layout import DRYERS

logger = logging.getLogger(__name__)


def parse_device_keys(value: str) -> dict[str, str]:
    """'id=key,id=key' → {id: key}. 키는 token_urlsafe라 ','와 '='가 없다."""
    keys = {}
    for item in value.split(","):
        device_id, sep, key = item.strip().partition("=")
        if sep and device_id.strip() and key.strip():
            keys[device_id.strip()] = key.strip()
    return keys


def seed_layout(db: Session) -> list[str]:
    """배치도의 건조기 중 없는 것을 키 없이 등록하고, 등록한 장치 ID를 돌려준다."""
    existing_ids = set(db.scalars(select(Devices.device_id)))
    existing_names = set(db.scalars(select(Devices.device_name)))
    added = []
    for spot in DRYERS:
        if spot.device_id in existing_ids or spot.name in existing_names:
            continue
        db.add(Devices(device_id=spot.device_id, device_name=spot.name))
        db.flush()
        db.add(State(device_id=spot.device_id, state="not_used", updated_at=utcnow()))
        added.append(spot.device_id)
    return added


def apply_device_keys(db: Session, keys: dict[str, str]) -> tuple[list[str], list[str]]:
    """키를 맞춘 장치 ID와, DB에 없어 건너뛴 장치 ID를 돌려준다."""
    changed, missing = [], []
    for device_id, key in keys.items():
        device = db.get(Devices, device_id)
        if device is None:
            missing.append(device_id)
            continue
        digest = hash_device_key(key)
        if device.device_key_hash != digest:
            device.device_key_hash = digest
            changed.append(device_id)
    return changed, missing


def seed(engine: Engine) -> None:
    layout = os.getenv("SEED_LAYOUT", "0").lower() in {"1", "true", "yes"}
    keys = parse_device_keys(os.getenv("DEVICE_KEYS", ""))
    if not layout and not keys:
        return
    with Session(engine) as db, db.begin():
        added = seed_layout(db) if layout else []
        changed, missing = apply_device_keys(db, keys)
    if added:
        logger.warning("Seeded %d dryers from the layout.", len(added))
    if changed:
        logger.warning("Device keys set from DEVICE_KEYS: %s", ", ".join(changed))
    if missing:
        logger.warning("DEVICE_KEYS lists unknown devices: %s", ", ".join(missing))


def run_on_startup(engine: Engine) -> None:
    try:
        seed(engine)
    except Exception as error:  # DB가 잠시 닿지 않아도 서버는 뜬다(요청 때 503).
        logger.warning("Startup seed skipped (%s).", type(error).__name__)
