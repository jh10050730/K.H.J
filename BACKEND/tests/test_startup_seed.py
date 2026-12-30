"""서버 시작 때 건조기 배치와 ESP32 키를 넣는 services/startup_seed.py."""
from sqlalchemy import func, select

from models.devices import Devices
from models.state import State
from services.device_keys import hash_device_key
from services.dryer_layout import DRYERS
from services.startup_seed import apply_device_keys, parse_device_keys, seed_layout


def test_parse_device_keys_skips_blank_and_broken_items():
    assert parse_device_keys("") == {}
    assert parse_device_keys(" r1-left-1f-01 = abc_-1 , broken, =nokey, id= ") == {"r1-left-1f-01": "abc_-1"}


def test_seed_layout_adds_only_missing_dryers(db):
    db.add(Devices(device_id=DRYERS[0].device_id, device_name=DRYERS[0].name, device_key_hash="kept"))
    db.flush()
    added = seed_layout(db)
    assert len(added) == len(DRYERS) - 1
    assert db.scalar(select(func.count()).select_from(Devices)) == len(DRYERS)
    assert db.get(Devices, DRYERS[0].device_id).device_key_hash == "kept"
    assert db.get(State, DRYERS[1].device_id).state == "not_used"
    assert seed_layout(db) == []  # 두 번째 시작에는 아무것도 더하지 않는다.


def test_apply_device_keys_stores_hash_and_reports_unknown(db):
    seed_layout(db)
    changed, missing = apply_device_keys(db, {"r1-left-1f-01": "esp-key", "nope": "x"})
    assert changed == ["r1-left-1f-01"] and missing == ["nope"]
    assert db.get(Devices, "r1-left-1f-01").device_key_hash == hash_device_key("esp-key")
    assert apply_device_keys(db, {"r1-left-1f-01": "esp-key"}) == ([], [])  # 같은 키면 그대로.
