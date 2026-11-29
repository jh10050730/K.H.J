from fastapi import APIRouter, Depends, HTTPException, Query, Response
from sqlalchemy import select
from sqlalchemy.orm import Session

from auth.auth_admin import get_admin
from database.connection import Create_db
from models.devices import Devices
from models.state import State
from models.state_log import State_log
from Schemas.application import AvailabilityPatch
from services.common import iso, utcnow
from services.device_keys import issue_device_key
from services.devices import device_view, locked_device, locked_state

router_devices = APIRouter()


@router_devices.get("/api/v1/devices")
def list_devices(q: str = Query("", max_length=100),
                 state: str | None = None, available: bool | None = None,
                 db: Session = Depends(Create_db)):
    devices = db.scalars(select(Devices).order_by(Devices.device_id)).all()
    items = [device_view(db, device) for device in devices
             if q.lower() in device.device_id.lower() or q.lower() in device.device_name.lower()]
    return [item for item in items if (state is None or item["state"] == state)
            and (available is None or item["available"] == available)]


@router_devices.get("/api/v1/devices/{device_id}")
def device_detail(device_id: str, db: Session = Depends(Create_db)):
    device = db.get(Devices, device_id)
    if device is None:
        raise HTTPException(404, "장치가 존재하지 않습니다.")
    return device_view(db, device)


@router_devices.get("/api/v1/admin/devices", dependencies=[Depends(get_admin)])
def admin_devices(db: Session = Depends(Create_db)):
    return [device_view(db, device) for device in db.scalars(select(Devices).order_by(Devices.device_id))]


@router_devices.get("/api/v1/admin/devices/{device_id}", dependencies=[Depends(get_admin)])
def admin_device(device_id: str, db: Session = Depends(Create_db)):
    return device_detail(device_id, db)


@router_devices.patch("/api/v1/admin/devices/{device_id}/availability", dependencies=[Depends(get_admin)])
def change_availability(device_id: str, data: AvailabilityPatch, db: Session = Depends(Create_db)):
    device = locked_device(db, device_id)
    state = locked_state(db, device_id)
    if bool(state and state.unavailable) == data.unavailable:
        raise HTTPException(409, "이미 요청한 이용 가능 상태입니다.")
    now = utcnow()
    if state is None:
        state = State(device_id=device_id, state="not_used", updated_at=now)
        db.add(state)
    state.unavailable = data.unavailable
    state.unavailable_reason = data.reason if data.unavailable else None
    db.add(State_log(device_id=device_id, state="unavailable" if data.unavailable else state.state,
                     created_at=now, unavailable_reason=state.unavailable_reason))
    db.commit()
    return device_view(db, device)


@router_devices.get("/api/v1/admin/devices/{device_id}/history", dependencies=[Depends(get_admin)])
def admin_history(device_id: str, limit: int = Query(50, ge=1, le=100), offset: int = Query(0, ge=0),
                  db: Session = Depends(Create_db)):
    if db.get(Devices, device_id) is None:
        raise HTTPException(404, "장치가 존재하지 않습니다.")
    logs = db.scalars(select(State_log).where(State_log.device_id == device_id)
                      .order_by(State_log.created_at.desc(), State_log.state_log_id.desc()).offset(offset).limit(limit))
    return {"state_changes": [{"id": log.state_log_id, "state": log.state,
                               "created_at": iso(log.created_at),
                               "unavailable_reason": log.unavailable_reason} for log in logs]}


@router_devices.post("/api/v1/admin/devices/{device_id}/key", dependencies=[Depends(get_admin)],
                     summary="장치 인증키 발급·재발급")
def rotate_device_key(device_id: str, response: Response, db: Session = Depends(Create_db)):
    device = locked_device(db, device_id)
    key = issue_device_key(device)
    db.commit()
    response.headers["Cache-Control"] = "no-store"
    return {"device_id": device_id, "device_key": key,
            "message": "새 장치 인증키입니다. 다시 볼 수 없으니 ESP32에 바로 설정해 주세요. 이전 키는 더 이상 쓸 수 없습니다."}
