"""Register a dryer or issue its device key in the backend database."""

import argparse
import os
import sys
from pathlib import Path

from pydantic import BaseModel, ValidationError
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
local_settings = ROOT / ".env.local"
if local_settings.is_file():
    os.environ.setdefault("JHY_ENV_FILE", str(local_settings))

from database.connection import SessionLocal
from models.devices import Devices
from models.state import State
from Schemas.fields import DeviceID, Name
from services.common import utcnow
from services.device_keys import issue_device_key


class DeviceRegistration(BaseModel):
    device_id: DeviceID
    name: Name


def print_key(device_id: str, key: str) -> None:
    print(f"Device key for {device_id} (shown once; set it as X-Device-Key on the ESP32):")
    print(key)


def add_device(parser, args):
    if not args.name:
        parser.error("add-device needs a name.")
    try:
        registration = DeviceRegistration(device_id=args.device_id, name=args.name)
    except ValidationError:
        parser.error("Enter a valid device ID and a nonblank name of up to 24 characters.")

    with SessionLocal.begin() as db:
        device = Devices(device_id=registration.device_id, device_name=registration.name)
        key = issue_device_key(device)
        try:
            db.add(device)
            db.flush()
        except IntegrityError:
            raise SystemExit("The device ID or name already exists.") from None
        db.add(State(device_id=registration.device_id, state="not_used", updated_at=utcnow()))
    print("Device registered.")
    print_key(registration.device_id, key)


def rotate_key(args):
    with SessionLocal.begin() as db:
        device = db.scalar(select(Devices).where(Devices.device_id == args.device_id).with_for_update())
        if device is None:
            raise SystemExit("The device does not exist.")
        key = issue_device_key(device)
    print("The previous key no longer works.")
    print_key(args.device_id, key)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("add-device", "rotate-key"))
    parser.add_argument("device_id")
    parser.add_argument("name", nargs="?")
    args = parser.parse_args()
    if args.action == "add-device":
        add_device(parser, args)
    else:
        rotate_key(args)


if __name__ == "__main__":
    main()
