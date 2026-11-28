"""Register a dryer in the backend database."""

import argparse
import os
from pathlib import Path
import sys

from pydantic import BaseModel, ValidationError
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


class DeviceRegistration(BaseModel):
    device_id: DeviceID
    name: Name


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("add-device",))
    parser.add_argument("device_id")
    parser.add_argument("name")
    args = parser.parse_args()
    try:
        registration = DeviceRegistration(device_id=args.device_id, name=args.name)
    except ValidationError:
        parser.error("Enter a valid device ID and a nonblank name of up to 24 characters.")

    with SessionLocal.begin() as db:
        try:
            db.add(Devices(device_id=registration.device_id, device_name=registration.name))
            db.flush()
        except IntegrityError:
            raise SystemExit("The device ID or name already exists.") from None
        db.add(State(device_id=registration.device_id, state="not_used", updated_at=utcnow()))
    print("Device registered.")


if __name__ == "__main__":
    main()
