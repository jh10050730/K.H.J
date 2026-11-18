from datetime import timedelta

from fastapi import HTTPException
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from models.account import User_Settings
from models.devices import Devices
from models.notification import NOTIFICATION_KINDS, Notification
from models.state import State
from models.state_log import State_log
from models.subscribe import Subscribe
from models.subscribe_log import Subscribe_log
from services.common import iso, utc, utcnow


def locked_device(db: Session, device_id: str):
    device = db.scalar(select(Devices).where(Devices.device_id == device_id).with_for_update())
    if device is None:
        raise HTTPException(404, "장치가 존재하지 않습니다.")
    return device


def notify(db: Session, user_id: bytes, device_id: str, kind: str, event_key: str, when):
    settings = db.get(User_Settings, user_id)
    if settings and (not settings.notifications_enabled or not getattr(settings, kind)):
        return
    labels = {"completed": "건조가 완료되었습니다.", "paused": "건조기가 일시정지되었습니다.",
              "stopped": "건조기가 중단되었습니다."}
    db.add(Notification(user_id=user_id, device_id=device_id, kind=kind,
                        event_key=event_key, message=f"{device_id}: {labels[kind]}", created_at=when))


def apply_device_state(db: Session, device_id: str, data):
    locked_device(db, device_id)
    if data.device_id and data.device_id != device_id:
        raise HTTPException(422, "경로와 본문의 장치 ID가 일치하지 않습니다.")
    when = utc(data.measured_at) if data.measured_at else utcnow()
    if when > utcnow() + timedelta(minutes=5):
        raise HTTPException(422, "미래의 측정 시각은 허용되지 않습니다.")
    state = db.scalar(select(State).where(State.device_id == device_id).with_for_update()
                      .execution_options(populate_existing=True))
    if state and when < state.updated_at:
        db.commit()
        return False
    old_state = state.state if state else None
    if state is None:
        state = State(device_id=device_id)
        db.add(state)
    state.state = data.state
    state.updated_at = when
    state.elapsed_seconds = data.elapsed_seconds
    state.remaining_seconds = data.remaining_seconds
    state.progress = data.progress
    state.sensor_error = data.sensor_error
    if old_state != data.state:
        log = State_log(device_id=device_id, state=data.state, created_at=when)
        db.add(log)
        db.flush()
        subscriptions = list(db.scalars(select(Subscribe).where(Subscribe.device_id == device_id).with_for_update()))
        for subscription in subscriptions:
            if data.state in NOTIFICATION_KINDS:
                notify(db, subscription.user_id, device_id, data.state, f"state:{log.state_log_id}:{data.state}", when)
            if data.state in {"not_used", "completed", "stopped"}:
                db.add(Subscribe_log(user_id=subscription.user_id, device_id=device_id,
                                     state="not_subscribed", created_at=when))
                db.delete(subscription)
    db.commit()
    return True


def device_view(db: Session, device: Devices):
    state = db.get(State, device.device_id)
    status = state.state if state else "unknown"
    return {
        "device_id": device.device_id, "device_name": device.device_name, "state": status,
        "available": status in {"not_used", "completed", "stopped"},
        "sensor_error": state.sensor_error if state else None,
        "last_updated_at": iso(state.updated_at) if state else None,
        "elapsed_seconds": state.elapsed_seconds if state else None,
        "remaining_seconds": state.remaining_seconds if state else None,
        "progress": state.progress if state else None,
        "subscriber_count": db.scalar(select(func.count()).select_from(Subscribe).where(Subscribe.device_id == device.device_id)),
    }
