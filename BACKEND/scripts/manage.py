"""Register a dryer, issue its device key, or create an account in the backend database.

    python scripts/manage.py add-device <device_id> "<name>"
    python scripts/manage.py add-layout [--dry-run]   (실제 세탁실 건조기 배치를 키 없이 한 번에 등록)
    python scripts/manage.py rotate-key <device_id>
    python scripts/manage.py add-user <email> "<name>" <number> [--gender male|female]

add-user asks for the password without echoing it (or reads one line from stdin when piped).
An account becomes an admin when its email is listed in ADMIN_EMAILS.
"""

import argparse
import getpass
import os
import sys
from pathlib import Path

from pwdlib import PasswordHash
from pydantic import BaseModel, EmailStr, ValidationError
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
from models.users import Users
from Schemas.fields import DeviceID, Gender, Name, Password, StudentNumber
from services.common import utcnow
from services.dryer_layout import DRYERS
from services.device_keys import issue_device_key


class DeviceRegistration(BaseModel):
    device_id: DeviceID
    name: Name


class UserRegistration(BaseModel):
    email: EmailStr
    name: Name
    number: StudentNumber
    gender: Gender | None = None
    password: Password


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


def add_layout(args):
    """services/dryer_layout.py의 건조기를 모두 등록한다. 이미 있는 장치는 건너뛴다.
    키는 발급하지 않는다(ESP32를 연결할 때 rotate-key로 발급). 키가 없으면 상태를 보낼 수 없다."""
    added = skipped = 0
    with SessionLocal.begin() as db:
        existing_ids = set(db.scalars(select(Devices.device_id)))
        existing_names = set(db.scalars(select(Devices.device_name)))
        for spot in DRYERS:
            if spot.device_id in existing_ids:
                skipped += 1
                continue
            if spot.name in existing_names:
                raise SystemExit(f"Another device already uses the name {spot.name}.")
            print(f"{'(dry run) ' if args.dry_run else ''}add {spot.device_id}  {spot.name}")
            added += 1
            if args.dry_run:
                continue
            db.add(Devices(device_id=spot.device_id, device_name=spot.name))
            db.flush()
            db.add(State(device_id=spot.device_id, state="not_used", updated_at=utcnow()))
        if args.dry_run:
            db.rollback()
    verb = "would add" if args.dry_run else "added"
    print(f"Layout: {verb} {added}, already registered {skipped}, total {len(DRYERS)} dryers.")
    if added and not args.dry_run:
        print("No keys were issued. When connecting an ESP32: python scripts/manage.py rotate-key <device_id>")


def rotate_key(args):
    with SessionLocal.begin() as db:
        device = db.scalar(select(Devices).where(Devices.device_id == args.device_id).with_for_update())
        if device is None:
            raise SystemExit("The device does not exist.")
        key = issue_device_key(device)
    print("The previous key no longer works.")
    print_key(args.device_id, key)


def read_password() -> str:
    if not sys.stdin.isatty():  # piped (scripts, tests): one line from stdin
        return sys.stdin.readline().rstrip("\r\n")
    first = getpass.getpass("Password (8+ characters): ")
    if first != getpass.getpass("Password again: "):
        raise SystemExit("The passwords do not match.")
    return first


def add_user(parser, args):
    try:
        data = UserRegistration(email=args.email, name=args.name, number=args.number,
                                gender=args.gender, password=read_password())
    except ValidationError as error:
        fields = ", ".join(str(e["loc"][0]) for e in error.errors())
        parser.error(f"Check these values: {fields} (password needs 8+ characters, number is 4 digits).")
    email = str(data.email).lower()
    with SessionLocal.begin() as db:
        if db.scalar(select(Users.user_id).where(Users.email == email)) is not None:
            raise SystemExit("That email is already registered.")
        if db.scalar(select(Users.user_id).where(Users.number == data.number)) is not None:
            raise SystemExit("That student number is already registered.")
        db.add(Users(email=email, password_hash=PasswordHash.recommended().hash(data.password),
                     name=data.name, number=data.number, gender=data.gender))
    admins = {v.strip().lower() for v in os.getenv("ADMIN_EMAILS", "").split(",") if v.strip()}
    print(f"Account created: {email}")
    print("This account is an admin." if email in admins
          else "Add this email to ADMIN_EMAILS and recreate the API container to make it an admin.")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    actions = parser.add_subparsers(dest="action", required=True)
    device = actions.add_parser("add-device", help="register a dryer and print its key")
    device.add_argument("device_id")
    device.add_argument("name")
    layout = actions.add_parser("add-layout", help="register every dryer in services/dryer_layout.py (no keys)")
    layout.add_argument("--dry-run", action="store_true", help="only print what would be added")
    rotate = actions.add_parser("rotate-key", help="issue a new key for a dryer")
    rotate.add_argument("device_id")
    user = actions.add_parser("add-user", help="create an account (e.g. the first admin)")
    user.add_argument("email")
    user.add_argument("name")
    user.add_argument("number", help="4-digit student number (unique)")
    user.add_argument("--gender", choices=("male", "female"))
    args = parser.parse_args()
    if args.action == "add-device":
        add_device(parser, args)
    elif args.action == "add-user":
        add_user(parser, args)
    elif args.action == "add-layout":
        add_layout(args)
    else:
        rotate_key(args)


if __name__ == "__main__":
    main()
