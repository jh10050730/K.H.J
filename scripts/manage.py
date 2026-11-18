"""Local device registration and administrator management."""
import argparse
import json
import os
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
os.environ.setdefault("JHY_ENV_FILE", str(ROOT / ".env.local") if (ROOT / ".env.local").exists() else str(ROOT / ".env"))

from sqlalchemy import select
from database.connection import SessionLocal
from models.devices import Devices
from models.state import State
from models.users import Users
from services.common import utcnow


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="action", required=True)
    device = commands.add_parser("add-device")
    device.add_argument("device_id")
    device.add_argument("name")
    administrator = commands.add_parser("grant-admin")
    administrator.add_argument("email")
    args = parser.parse_args()
    with SessionLocal() as db:
        if args.action == "add-device":
            if not 1 <= len(args.device_id) <= 24 or not 1 <= len(args.name.strip()) <= 24:
                raise SystemExit("Device ID and name must contain 1-24 characters.")
            if db.get(Devices, args.device_id) or db.scalar(select(Devices).where(Devices.device_name == args.name)):
                raise SystemExit("Device already exists.")
            db.add(Devices(device_id=args.device_id, device_name=args.name))
            db.flush()
            db.add(State(device_id=args.device_id, state="not_used", updated_at=utcnow()))
            db.commit()
            print("Device registered.")
        else:
            email = args.email.lower()
            if db.scalar(select(Users).where(Users.email == email)) is None:
                raise SystemExit("A verified, registered account is required before granting admin access.")
            env_file = Path(os.environ["JHY_ENV_FILE"])
            lines = env_file.read_text(encoding="utf-8").splitlines()
            existing = {item.strip() for item in os.getenv("ADMIN_EMAILS", "").split(",") if item.strip()}
            existing.add(email)
            lines = [line for line in lines if not line.startswith("ADMIN_EMAILS=")]
            lines.append("ADMIN_EMAILS=" + json.dumps(",".join(sorted(existing))))
            env_file.write_text("\n".join(lines) + "\n", encoding="utf-8")
            print("Administrator allowlist updated. Restart the API to load the configuration.")


if __name__ == "__main__":
    main()
