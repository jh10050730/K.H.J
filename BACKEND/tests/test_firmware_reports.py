"""ESP32 펌웨어(EMBEDDED)가 실제로 보내는 형태의 보고.

펌웨어는 상태 변경을 대기열에 보관했다가 네트워크가 돌아오면 오래된 것부터 한꺼번에 보내고,
응답을 못 받으면 같은 보고를 다시 보낸다. 각 보고에는 측정 시각(measured_at, "…Z" 형식)이 붙는다.
"""
import json
from datetime import timedelta

import pytest
from conftest import report, telemetry
from sqlalchemy import func, select

from models.state import State
from models.state_log import State_log
from Schemas.senser_schema import Device_State
from services.common import utcnow

# test/host/test_dryer_state.c의 "json" 출력에서 가져온 예시 (펌웨어 dryer_build_report_json 결과)
FIRMWARE_EXAMPLES = [
    ('{"state":"used","Vibration":true,"Current":true,"V_Data_before":[0.0100,-0.0200,0.9800],'
    '"V_Data_After":[0.0300,0.0000,1.0100],"C_Data":"1.666"}'),
    ('{"state":"paused","Vibration":true,"Current":false,"V_Data_before":[0.0100,-0.0200,0.9800],'
    '"V_Data_After":[0.0300,0.0000,1.0100],"C_Data":"1.666","measured_at":"2026-12-31T23:59:59Z"}'),
    ('{"state":"error","Vibration":false,"Current":false,"V_Data_before":[0.0100,-0.0200,0.9800],'
    '"V_Data_After":[0.0300,0.0000,1.0100],"C_Data":"1.666","measured_at":"2026-12-31T23:59:59Z",'
    '"sensor_error":"가속도 센서(MPU6050/ADXL345) 응답 없음"}'),
    ('{"state":"error","Vibration":false,"Current":false,"V_Data_before":[0.0100,-0.0200,0.9800],'
    '"V_Data_After":[0.0300,0.0000,1.0100],"C_Data":"1.666","measured_at":"2026-12-31T23:59:59Z",'
    '"sensor_error":"전류값이 측정 범위를 벗어남 (배선 확인)"}'),
]


def zulu(dt):
    """펌웨어 dryer_format_utc와 같은 형식"""
    return dt.strftime("%Y-%m-%dT%H:%M:%SZ")


def firmware(state, at, **extra):
    body = telemetry(state, measured_at=zulu(at), **extra)
    if state == "paused":
        body["Vibration"] = True  # 가동 중 진동만 남은 경우
    return body


def log_states(db):
    return db.scalars(select(State_log.state).where(State_log.device_id == "dryer-01")
                      .order_by(State_log.created_at, State_log.state_log_id)).all()


@pytest.mark.parametrize("raw", FIRMWARE_EXAMPLES)
def test_firmware_payloads_pass_schema(raw):
    Device_State.model_validate(json.loads(raw))


def test_queued_reports_after_outage_are_judged_by_measured_time(client, device, db):
    """Wi-Fi가 끊긴 동안 쌓인 보고를 나중에 한꺼번에 보내도 측정 시각으로 가동 시간을 판정한다."""
    start = utcnow().replace(microsecond=0) - timedelta(hours=1)
    queue = [firmware("used", start), firmware("paused", start + timedelta(minutes=30)),
             firmware("used", start + timedelta(minutes=32)), firmware("not_used", start + timedelta(minutes=45))]
    states = [report(client, body).json()["data"]["state"] for body in queue]
    assert states == ["used", "paused", "used", "completed"]
    assert log_states(db) == ["used", "paused", "used", "completed"]
    times = db.scalars(select(State_log.created_at).order_by(State_log.created_at)).all()
    assert [t.replace(tzinfo=None) for t in times] == [
        (start + timedelta(minutes=m)).replace(tzinfo=None) for m in (0, 30, 32, 45)]


def test_queued_short_run_is_stopped(client, device):
    start = utcnow().replace(microsecond=0) - timedelta(hours=1)
    report(client, firmware("used", start))
    end = report(client, firmware("not_used", start + timedelta(minutes=12)))
    assert end.json()["data"]["state"] == "stopped"


def test_resent_report_is_not_stored_twice(client, device, db):
    """응답을 못 받아 같은 보고를 다시 보내도 기록이 중복되지 않는다(측정 시각이 식별값 역할)."""
    start = utcnow().replace(microsecond=0) - timedelta(hours=1)
    used = firmware("used", start)
    ended = firmware("not_used", start + timedelta(minutes=41))
    for body in (used, used, ended, ended, ended):
        assert report(client, body).status_code == 200
    assert log_states(db) == ["used", "completed"]
    assert db.get(State, "dryer-01").state == "completed"
    # 더 오래된 보고가 늦게 다시 도착해도 최신 상태를 되돌리지 않는다.
    assert report(client, used).json()["data"]["state"] == "completed"
    assert db.scalar(select(func.count()).select_from(State_log)) == 2


def test_sensor_error_after_retries_is_shown(client, device):
    at = utcnow().replace(microsecond=0) - timedelta(seconds=5)
    body = firmware("error", at, sensor_error="가속도 센서(MPU6050/ADXL345) 응답 없음")
    body["Vibration"] = body["Current"] = False
    assert report(client, body).json()["data"]["state"] == "error"
    view = client.get("/api/v1/devices/dryer-01").json()
    assert view["state"] == "error"
    assert view["sensor_error"] == "가속도 센서(MPU6050/ADXL345) 응답 없음"
    assert view["available"] is False
    # 센서가 회복되면 오류 표시가 사라진다.
    assert report(client, firmware("not_used", at + timedelta(seconds=4))).status_code == 200
    view = client.get("/api/v1/devices/dryer-01").json()
    assert view["state"] == "not_used" and view["sensor_error"] is None
