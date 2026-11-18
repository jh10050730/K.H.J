from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from database.connection import Create_db
from Schemas.senser_schema import Device_State
from services.devices import apply_device_state

router_dev = APIRouter()


def state_response(device_id, data):
    return {"success": True, "message": "Success data", "data": {
        "deviceID": device_id, "state": data.state, "Vibration": data.Vibration,
        "V_Data_before": data.V_data_before, "V_Data_After": data.V_data_after,
        "Current": data.Current, "C_Data": data.C_data,
        "elapsed_seconds": data.elapsed_seconds, "remaining_seconds": data.remaining_seconds,
        "progress": data.progress}}


@router_dev.patch("/api/v1/state/{device_id}")
def update_state(device_id: str, state_data: Device_State, db: Session = Depends(Create_db)):
    apply_device_state(db, device_id, state_data)
    return state_response(device_id, state_data)


@router_dev.post("/api/v1/devices/{device_id}/events")
def device_event(device_id: str, data: Device_State, db: Session = Depends(Create_db)):
    applied = apply_device_state(db, device_id, data)
    response = state_response(device_id, data)
    if data.vibration_hz is not None:
        response["data"]["vibration_hz"] = data.vibration_hz
    return {**response, "applied": applied}
