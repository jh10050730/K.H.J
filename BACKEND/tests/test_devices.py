from datetime import timedelta

import pytest
from sqlalchemy import func, select

from conftest import login, report, telemetry
from models.devices import Devices
from models.state import State
from models.state_log import State_log
from models.subscribe import Subscribe
from models.subscribe_log import Subscribe_log
from services.common import iso, utcnow


def test_original_state_api_accepts_both_field_spellings(client, device, db):
    response = report(client, telemetry())
    assert response.status_code == 200
    assert response.json()["data"]["state"] == "used"
    assert response.json()["data"]["deviceID"] == device.device_id
    old = telemetry()
    old["V_data_before"] = old.pop("V_Data_before")
    old["V_data_after"] = old.pop("V_Data_After")
    old["C_data"] = old.pop("C_Data")
    assert report(client, old).status_code == 200
    assert len(client.get("/api/v1/state/all").json()) == 1
    assert client.get("/api/v1/state/dryer-01").json()["state"] == "used"
    assert db.scalar(select(func.count()).select_from(State_log)) == 1
    assert client.get("/api/v1/state/missing").status_code == 404
    assert client.patch("/api/v1/state/missing", json=telemetry()).status_code == 404


@pytest.mark.parametrize("change", [{"state": "invalid"}, {"Current": False}, {"C_Data": "NaN"},
                                    {"C_Data": "-1"}, {"V_Data_before": [1, 2]}, {"device_id": "other"}])
def test_invalid_sensor_data(client, device, change):
    assert report(client, telemetry(**change)).status_code == 422


def test_late_measurement_preserves_latest_state_and_log(client, device, db):
    now = utcnow()
    assert report(client, telemetry(measured_at=iso(now))).status_code == 200
    first_seen = db.get(State, "dryer-01").last_seen_at
    past = telemetry("not_used", measured_at=iso(now - timedelta(seconds=1)))
    assert report(client, past).status_code == 200
    row = db.get(State, "dryer-01")
    assert row.state == "used" and row.updated_at == now and row.last_seen_at >= first_seen
    assert db.scalar(select(func.count()).select_from(State_log)) == 1
    future = telemetry(measured_at=iso(now + timedelta(minutes=10)))
    assert report(client, future).status_code == 422


@pytest.mark.parametrize("reported,duration,end_state", [
    ("not_used", 3600, "completed"), ("stopped", 3600, "completed"), ("completed", 5, "stopped"),
    ("not_used", 40 * 60 - 1, "stopped"), ("not_used", 40 * 60, "completed"),
])
def test_run_end_releases_subscription_and_is_judged_by_duration(client, device, users, db,
                                                                 reported, duration, end_state):
    now = utcnow()
    assert report(client, telemetry(measured_at=iso(now - timedelta(seconds=duration)))).status_code == 200
    login(client)
    assert client.post("/api/v1/subscribe/add", json={"device_id": "dryer-01"}).json()["success"] is True
    client.cookies.clear()
    login(client, users[1].email)
    assert client.post("/api/v1/subscribe/add", json={"device_id": "dryer-01"}).status_code == 409
    response = report(client, telemetry(reported, measured_at=iso(now)))
    assert response.status_code == 200
    assert response.json()["data"]["state"] == end_state
    assert response.json()["data"]["reported_state"] == reported
    assert db.scalar(select(func.count()).select_from(Subscribe)) == 0
    assert db.scalar(select(Subscribe_log).where(Subscribe_log.state == "not_subscribed")) is not None
    status = client.get("/api/v1/devices/dryer-01").json()
    assert status["state"] == end_state and status["available"] is True
    assert not {"cycle_id", "started_at", "remaining_seconds", "progress", "expected_completed_at"} & status.keys()


def test_subscribe_cancel_only_own_and_documented_path(client, device, users, db):
    login(client)
    assert client.post("/api/v1/subscribe/add", json={"device_id": "dryer-01"}).status_code == 409
    report(client, telemetry())
    assert client.post("/api/v1/subscribe/add", json={"device_id": "dryer-01"}).json()["success"] is True
    assert client.post("/api/v1/subscribe/add", json={"device_id": "dryer-01"}).json()["success"] is False
    client.cookies.clear()
    login(client, users[1].email)
    assert client.request("DELETE", "/api/v1/subscribe/delete", json={"device_id": "dryer-01"}).json()["success"] is False
    assert db.scalar(select(func.count()).select_from(Subscribe)) == 1
    client.cookies.clear()
    login(client)
    response = client.request("DELETE", "/api/v1/subscribe/delete/1번 건조기", json={"device_id": "dryer-01"})
    assert response.json()["success"] is True
    assert db.scalar(select(func.count()).select_from(Subscribe)) == 0


def test_device_list_filters_and_distinguishes_sensor_error_from_offline(client, device, db):
    db.add(Devices(device_id="dryer-00", device_name="0번 건조기"))
    db.commit()
    items = client.get("/api/v1/devices").json()
    assert [item["device_id"] for item in items] == ["dryer-00", "dryer-01"]
    assert all(item["communication_error"] for item in items)
    assert len(client.get("/api/v1/devices?q=1번").json()) == 1
    assert client.get("/api/v1/devices?q=missing").json() == []

    assert report(client, telemetry("error", sensor_error="센서 연결 오류")).status_code == 200
    status = client.get("/api/v1/devices?state=error").json()[0]
    assert status["state"] == "error" and status["sensor_error"] == "센서 연결 오류"
    assert status["communication_error"] is False and status["available"] is False
    assert report(client, telemetry("not_used")).status_code == 200
    status = client.get("/api/v1/devices?available=true").json()[0]
    assert status["state"] == "not_used" and status["sensor_error"] is None


def test_demo_devices_never_show_communication_error(client, device, db, monkeypatch):
    db.add(Devices(device_id="demo-01", device_name="데모 건조기"))
    db.add(State(device_id="demo-01", state="used", updated_at=utcnow(),
                 last_seen_at=utcnow() - timedelta(days=30)))
    db.commit()
    monkeypatch.setenv("DEMO_DEVICE_IDS", " demo-01 , ")
    items = {item["device_id"]: item for item in client.get("/api/v1/devices").json()}
    assert items["demo-01"]["online"] is True and items["demo-01"]["communication_error"] is False
    assert items["demo-01"]["state"] == "used"
    assert items["dryer-01"]["communication_error"] is True  # 실제 장치는 그대로 검사한다.
    monkeypatch.delenv("DEMO_DEVICE_IDS")
    assert client.get("/api/v1/devices/demo-01").json()["communication_error"] is True


def test_availability_override_survives_sensor_updates(client, device, users):
    login(client, "admin@example.com")
    url = "/api/v1/admin/devices/dryer-01/availability"
    assert client.patch(url, json={"unavailable": True, "reason": "점검"}).json()["state"] == "unavailable"
    assert client.patch(url, json={"unavailable": True}).status_code == 409
    report(client, telemetry())
    assert client.get("/api/v1/devices/dryer-01").json()["unavailable_reason"] == "점검"
    assert client.patch(url, json={"unavailable": False}).json()["state"] == "used"
    history = client.get("/api/v1/admin/devices/dryer-01/history").json()
    assert set(history) == {"state_changes"}
    assert any(log["state"] == "unavailable" and log["unavailable_reason"] == "점검"
               for log in history["state_changes"])
