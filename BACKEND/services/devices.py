import os
from uuid import uuid4
from datetime import timedelta

from fastapi import HTTPException
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from models.devices import Devices
from models.notification import Notification
from models.state import State
from models.state_log import State_log
from models.subscribe import Subscribe
from models.subscribe_log import Subscribe_log
from Schemas.senser_schema import Device_State
from services.common import iso, utc, utcnow
from services.push import run_end_message

IDLE_STATES = {"not_used", "completed", "stopped"}
RUNNING_STATES = {"used", "paused"}
FINISHED_STATES = {"completed", "stopped"}


def run_complete_minutes() -> int:
    # 요구사항: 40분 미만 사용 후 멈추면 작동 중단(stopped), 40분 이상이면 건조 완료(completed)
    return int(os.getenv("RUN_COMPLETE_MINUTES", "40"))


def demo_device_ids() -> set[str]:
    """시연용 장치(DEMO_DEVICE_IDS, 쉼표 구분)는 보고가 끊겨도 통신 오류로 표시하지 않는다."""
    return {value.strip() for value in os.getenv("DEMO_DEVICE_IDS", "").split(",") if value.strip()}


def run_started_at(db: Session, device_id: str):
    """이번 가동이 시작된 시각: 장치가 마지막으로 멈춰 있던 기록 이후 첫 'used' 기록.
    관리자 점검 기록(unavailable)은 가동 구간을 나누지 않는다."""
    last_idle = db.scalar(select(func.max(State_log.created_at))
                          .where(State_log.device_id == device_id, State_log.state.in_(IDLE_STATES | {"error"})))
    query = select(func.min(State_log.created_at)).where(State_log.device_id == device_id,
                                                         State_log.state == "used")
    if last_idle is not None:
        query = query.where(State_log.created_at > last_idle)
    return db.scalar(query)


def judge_end_state(db: Session, device_id: str, previous: str, reported: str, ended_at) -> str:
    """가동(used/paused)이 끝나면 사용 시간으로 완료·중단을 서버가 판정한다."""
    if previous in FINISHED_STATES and reported in IDLE_STATES:
        return previous  # 판정 결과는 다음 가동이 시작될 때까지 유지한다.
    if previous not in RUNNING_STATES or reported not in IDLE_STATES:
        return reported
    started_at = run_started_at(db, device_id)
    if started_at is None:
        return reported
    elapsed = utc(ended_at) - utc(started_at)
    return "completed" if elapsed >= timedelta(minutes=run_complete_minutes()) else "stopped"


def locked_device(db: Session, device_id: str) -> Devices:
    device = db.scalar(select(Devices).where(Devices.device_id == device_id).with_for_update())
    if device is None:
        raise HTTPException(404, "장치가 존재하지 않습니다.")
    return device


def locked_state(db: Session, device_id: str) -> State | None:
    return db.get(State, device_id, with_for_update=True, populate_existing=True)


def apply_device_state(db: Session, device_id: str, data: Device_State,
                       released: list[tuple[bytes, bytes | None]] | None = None) -> str:
    """센서 상태를 저장하고, 서버가 판정해 저장한 최종 상태를 돌려준다.

    released를 넘기면 가동 종료로 선택(구독)이 풀린 (사용자 ID, 알림 이력 ID)를 담는다(푸시 알림 대상).
    """
    if data.device_id and data.device_id != device_id:
        raise HTTPException(422, "경로와 본문의 장치 ID가 일치하지 않습니다.")
    received_at = utcnow()
    measured_at = utc(data.measured_at) if data.measured_at else received_at
    if measured_at > received_at + timedelta(minutes=5):
        raise HTTPException(422, "미래의 측정 시각은 허용되지 않습니다.")

    device = locked_device(db, device_id)
    state = locked_state(db, device_id)
    if state is None:
        state = State(device_id=device_id, state="not_used", updated_at=measured_at)
        db.add(state)
    elif state.last_seen_at is not None and measured_at < state.updated_at:
        state.last_seen_at = max(received_at, state.last_seen_at)
        db.commit()
        return state.state

    new_state = judge_end_state(db, device_id, state.state, data.state, measured_at)
    if state.state != new_state:
        db.add(State_log(device_id=device_id, state=new_state, created_at=measured_at))
        if new_state in IDLE_STATES:
            subscriptions = db.scalars(select(Subscribe).where(Subscribe.device_id == device_id)
                                       .with_for_update()).all()
            message = run_end_message(new_state, device_id, device.device_name) if new_state in FINISHED_STATES else None
            for subscription in subscriptions:
                notification_id = None
                if message:  # 앱 알림 탭에 남길 이력(푸시는 응답 뒤에 보낸다)
                    notification_id = uuid4().bytes
                    db.add(Notification(id=notification_id, user_id=subscription.user_id, device_id=device_id,
                                        type="run_end", state=new_state, title=message[0], body=message[1],
                                        created_at=measured_at))
                db.add(Subscribe_log(user_id=subscription.user_id, device_id=device_id,
                                     state="not_subscribed", created_at=measured_at))
                db.delete(subscription)
                if released is not None:
                    released.append((subscription.user_id, notification_id))

    state.state = new_state
    state.updated_at = measured_at
    state.last_seen_at = max(received_at, state.last_seen_at or received_at)
    state.sensor_error = data.sensor_error or ("센서 오류" if new_state == "error" else None)
    db.commit()
    return new_state


def device_view(db: Session, device: Devices) -> dict:
    row = db.get(State, device.device_id)
    status = row.state if row else "unknown"
    unavailable = bool(row and row.unavailable)
    sensor_error = row.sensor_error if row else None
    last_seen_at = row.last_seen_at if row else None
    stale_seconds = int(os.getenv("DEVICE_STALE_SECONDS", "120"))
    online = device.device_id in demo_device_ids() or (
        last_seen_at is not None and (utcnow() - last_seen_at).total_seconds() <= stale_seconds)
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
