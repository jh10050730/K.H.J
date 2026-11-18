from datetime import timedelta

import pytest
from conftest import login, report, telemetry
from sqlalchemy import func, select

from database.base import Base
from models.devices import Devices
from models.notification import Notification
from models.state import State
from models.state_log import State_log
from models.subscribe import Subscribe
from services.common import iso, utcnow


def test_original_state_api_accepts_both_field_spellings_without_auth(client, device):
    response = report(client, telemetry())
    assert response.status_code == 200
    assert response.json()["data"]["deviceID"] == device.device_id
    old = telemetry()
    old["V_data_before"] = old.pop("V_Data_before")
    old["V_data_after"] = old.pop("V_Data_After")
    old["C_data"] = old.pop("C_Data")
    assert report(client, old).status_code == 200
    assert len(client.get("/api/v1/state/all").json()) == 1
    assert client.get("/api/v1/state/dryer-01").json()["state"] == "used"
    assert client.patch("/api/v1/state/missing", json={"state": "used"}).status_code == 404


@pytest.mark.parametrize("state", ["used", "not_used", "paused", "error", "completed", "stopped", "unavailable"])
def test_state_is_taken_from_the_device_without_sensor_inference(client, device, state):
    response = report(client, {"state": state, "Current": True, "Vibration": False})
    assert response.status_code == 200
    assert client.get("/api/v1/devices/dryer-01").json()["state"] == state


@pytest.mark.parametrize("change", [{"state": "invalid"}, {"C_Data": "NaN"}, {"C_Data": "-1"},
                                    {"V_Data_before": [1, 2]}, {"device_id": "other"},
                                    {"elapsed_seconds": -1}, {"remaining_seconds": True},
                                    {"progress": 1.01}, {"vibration_hz": -1},
                                    {"measured_at": "0001-01-01T00:00:00+01:00"}])
def test_invalid_device_data(client, device, change):
    assert report(client, telemetry(**change)).status_code == 422


def test_minimal_state_and_event_requests_require_no_credentials(client, device, db):
    assert report(client, {"state": "used"}).status_code == 200
    url = "/api/v1/devices/dryer-01/events"
    assert client.post(url, json={"state": "paused"}).json()["applied"] is True
    assert client.post(url, json={"state": "used", "event_id": "old-firmware-id"}).status_code == 200
    assert client.post(url, json={"state": "paused", "event_id": "old-firmware-id"}).status_code == 200
    assert db.get(State, device.device_id).state == "paused"
    assert client.post(url, json={"vibration_hz": 12.5, "Current": True, "Vibration": True}).status_code == 422


def test_device_times_are_stored_without_server_estimation(client, device, db):
    values = {"state": "used", "elapsed_seconds": 75, "remaining_seconds": 900, "progress": 0.37}
    assert report(client, values).status_code == 200
    db.expire_all()
    status = client.get("/api/v1/devices/dryer-01").json()
    for key, value in values.items():
        assert status[key] == value
    assert "online" not in status and "cycle_id" not in status and "expected_completed_at" not in status
    assert report(client, {"state": "paused"}).status_code == 200
    status = client.get("/api/v1/devices/dryer-01").json()
    assert status["elapsed_seconds"] is None and status["remaining_seconds"] is None and status["progress"] is None


def test_delayed_device_state_does_not_overwrite_newer_measurements(client, device, db):
    now = utcnow()
    assert report(client, {"state": "used", "measured_at": iso(now)}).status_code == 200
    stale = {"state": "completed", "measured_at": iso(now - timedelta(seconds=1))}
    response = client.post("/api/v1/devices/dryer-01/events", json=stale)
    assert response.json()["applied"] is False
    assert db.get(State, device.device_id).state == "used"
    assert report(client, {"state": "paused", "measured_at": iso(now + timedelta(minutes=10))}).status_code == 422


@pytest.mark.parametrize("state,elapsed", [("completed", 60), ("stopped", 5000)])
def test_device_completion_controls_notifications_and_subscription_release(client, device, users, db, state, elapsed):
    report(client, {"state": "used"})
    for user in users[:2]:
        client.cookies.clear()
        login(client, user.email)
        assert client.post("/api/v1/subscribe/add", json={"device_id": device.device_id}).json()["success"]
    assert db.scalar(select(func.count()).select_from(Subscribe)) == 2
    payload = {"state": state, "elapsed_seconds": elapsed, "remaining_seconds": 0, "progress": 0.8}
    assert report(client, payload).status_code == 200
    assert report(client, payload).status_code == 200
    assert db.scalar(select(func.count()).select_from(Subscribe)) == 0
    rows = db.scalars(select(Notification)).all()
    assert len(rows) == 2 and all(row.kind == state for row in rows)
    assert db.scalar(select(func.count()).select_from(State_log)) == 2
    status = client.get("/api/v1/devices/dryer-01").json()
    assert status["state"] == state and status["elapsed_seconds"] == elapsed and status["progress"] == 0.8
    assert "cycle_id" not in client.get("/api/v1/notifications").json()[0]


def test_idle_state_is_not_reclassified_as_completed_or_stopped(client, device, users, db):
    report(client, {"state": "used"})
    login(client)
    client.post("/api/v1/subscribe/add", json={"device_id": device.device_id})
    report(client, {"state": "not_used", "elapsed_seconds": 5000})
    assert db.get(State, device.device_id).state == "not_used"
    assert db.scalar(select(func.count()).select_from(Notification)) == 0
    assert db.scalar(select(func.count()).select_from(Subscribe)) == 0


def test_pause_heartbeats_and_sensor_recovery(client, device, users, db):
    report(client, {"state": "used"})
    login(client)
    client.post("/api/v1/subscribe/add", json={"device_id": device.device_id})
    report(client, {"state": "paused"})
    report(client, {"state": "paused"})
    assert db.scalar(select(func.count()).select_from(Notification)) == 1
    assert db.scalar(select(func.count()).select_from(Subscribe)) == 1
    report(client, {"state": "error", "sensor_error": "sensor timeout"})
    assert client.get("/api/v1/devices/dryer-01").json()["sensor_error"] == "sensor timeout"
    report(client, {"state": "used"})
    assert client.get("/api/v1/devices/dryer-01").json()["sensor_error"] is None


def test_subscribe_cancel_only_own_and_documented_path(client, device, users, db):
    login(client)
    assert client.post("/api/v1/subscribe/add", json={"device_id": "dryer-01"}).status_code == 409
    report(client, {"state": "used"})
    assert client.post("/api/v1/subscribe/add", json={"device_id": "dryer-01"}).json()["success"]
    assert client.post("/api/v1/subscribe/add", json={"device_id": "dryer-01"}).json()["success"] is False
    client.cookies.clear()
    login(client, users[1].email)
    assert client.request("DELETE", "/api/v1/subscribe/delete", json={"device_id": "dryer-01"}).json()["success"] is False
    client.cookies.clear()
    login(client)
    assert client.delete("/api/v1/subscribe/delete/1번 건조기").json()["success"]
    assert db.scalar(select(func.count()).select_from(Subscribe)) == 0


def test_device_list_filtering_and_admin_state_history(client, device, users, db):
    db.add(Devices(device_id="dryer-00", device_name="0번 건조기"))
    db.commit()
    items = client.get("/api/v1/devices").json()
    assert [item["device_id"] for item in items] == ["dryer-00", "dryer-01"]
    assert len(client.get("/api/v1/devices?q=1번").json()) == 1
    assert client.get("/api/v1/devices?q=missing").json() == []
    report(client, {"state": "used"})
    assert client.get("/api/v1/devices?state=used&available=false").json()[0]["device_id"] == device.device_id
    login(client, "admin@example.com")
    history = client.get("/api/v1/admin/devices/dryer-01/history").json()
    assert list(history) == ["state_changes"] and history["state_changes"][0]["state"] == "used"


def test_server_notification_preferences_are_respected(client, device, users):
    report(client, {"state": "used"})
    login(client)
    client.patch("/api/v1/users/me/settings", json={"completed": False})
    client.post("/api/v1/subscribe/add", json={"device_id": device.device_id})
    report(client, {"state": "completed"})
    assert client.get("/api/v1/notifications").json() == []


def test_retired_tables_are_not_registered():
    assert not {"login_attempt", "device_runtime", "device_credential", "telemetry_event", "drying_cycle", "cycle_user"} & set(Base.metadata.tables)
    assert "password_verified_at" not in Base.metadata.tables["session"].c
    assert not {"theme", "vibration_enabled", "uncollected"} & set(Base.metadata.tables["user_settings"].c.keys())
