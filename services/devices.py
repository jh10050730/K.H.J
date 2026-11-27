import os
from datetime import timedelta

from fastapi import HTTPException
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from models.devices import Devices
from models.state import State
from models.state_log import State_log
from models.subscribe import Subscribe
from models.subscribe_log import Subscribe_log
from Schemas.senser_schema import Device_State
from services.common import iso, utc, utcnow


IDLE_STATES = {"not_used", "completed", "stopped"}


def locked_device(db: Session, device_id: str) -> Devices:
    device = db.scalar(select(Devices).where(Devices.device_id == device_id).with_for_update())
    if device is None:
        raise HTTPException(404, "장치가 존재하지 않습니다.")
    return device


def locked_state(db: Session, device_id: str) -> State | None:
    return db.get(State, device_id, with_for_update=True, populate_existing=True)


def apply_device_state(db: Session, device_id: str, data: Device_State) -> None:
    if data.device_id and data.device_id != device_id:
        raise HTTPException(422, "경로와 본문의 장치 ID가 일치하지 않습니다.")
    received_at = utcnow()
    measured_at = utc(data.measured_at) if data.measured_at else received_at
    if measured_at > received_at + timedelta(minutes=5):
        raise HTTPException(422, "미래의 측정 시각은 허용되지 않습니다.")

    locked_device(db, device_id)
    state = locked_state(db, device_id)
    if state is None:
        state = State(device_id=device_id, state="not_used", updated_at=measured_at)
        db.add(state)
    elif state.last_seen_at is not None and measured_at < state.updated_at:
        state.last_seen_at = max(received_at, state.last_seen_at)
        db.commit()
        return

    if state.state != data.state:
        db.add(State_log(device_id=device_id, state=data.state, created_at=measured_at))
        if data.state in IDLE_STATES:
            subscriptions = db.scalars(select(Subscribe).where(Subscribe.device_id == device_id)
                                       .with_for_update()).all()
            for subscription in subscriptions:
                db.add(Subscribe_log(user_id=subscription.user_id, device_id=device_id,
                                     state="not_subscribed", created_at=measured_at))
                db.delete(subscription)

    state.state = data.state
    state.updated_at = measured_at
    state.last_seen_at = max(received_at, state.last_seen_at or received_at)
    state.sensor_error = data.sensor_error or ("센서 오류" if data.state == "error" else None)
    db.commit()


def device_view(db: Session, device: Devices) -> dict:
    row = db.get(State, device.device_id)
    status = row.state if row else "unknown"
    unavailable = bool(row and row.unavailable)
    sensor_error = row.sensor_error if row else None
    last_seen_at = row.last_seen_at if row else None
    stale_seconds = int(os.getenv("DEVICE_STALE_SECONDS", "120"))
    online = last_seen_at is not None and (utcnow() - last_seen_at).total_seconds() <= stale_seconds
    display_state = "unavailable" if unavailable else ("error" if sensor_error else status)
    return {
        "device_id": device.device_id,
        "device_name": device.device_name,
        "state": display_state,
        "available": online and not unavailable and not sensor_error and status in IDLE_STATES,
        "unavailable": unavailable,
        "unavailable_reason": row.unavailable_reason if row else None,
        "sensor_error": sensor_error,
        "online": online,
        "communication_error": not online,
        "last_updated_at": iso(row.updated_at) if row else None,
        "last_seen_at": iso(last_seen_at),
        "subscriber_count": db.scalar(select(func.count()).select_from(Subscribe)
                                      .where(Subscribe.device_id == device.device_id)),
    }
