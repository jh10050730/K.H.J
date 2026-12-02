from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Security
from sqlalchemy.orm import Session

from database.connection import Create_db
from models.devices import Devices
from Schemas.senser_schema import Device_State
from services.device_keys import device_key_header, require_device_key
from services.devices import FINISHED_STATES, apply_device_state
from services.push import notify_run_end

router_dev = APIRouter()


def state_response(device_id, data, state):
    return {"success": True, "message": "Success data", "data": {
        "deviceID": device_id, "state": state, "reported_state": data.state, "Vibration": data.Vibration,
        "V_Data_before": data.V_data_before, "V_Data_After": data.V_data_after,
        "Current": data.Current, "C_Data": data.C_data}}


@router_dev.patch("/api/v1/state/{device_id}", summary="장치 상태 업데이트 (X-Device-Key 필요)")
def update_state(device_id: str, state_data: Device_State, background: BackgroundTasks,
                 db: Session = Depends(Create_db), device_key: str | None = Security(device_key_header)):
    device = db.get(Devices, device_id)
    if device is None:
        raise HTTPException(404, "장치가 존재하지 않습니다.")
    require_device_key(device, device_key)
    released: list[tuple[bytes, bytes | None]] = []
    state = apply_device_state(db, device_id, state_data, released)
    if state in FINISHED_STATES and released:
        # 응답을 보낸 뒤 FCM으로 알린다(장치 보고가 알림 때문에 늦어지지 않게).
        background.add_task(notify_run_end, device_id, device.device_name, state, released)
    return state_response(device_id, state_data, state)
