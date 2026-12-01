"""API 문서(/docs) 그룹: 앱 개발자가 장치·관리자 API와 헷갈리지 않게 나눈다."""
from api.docs import ADMIN, DEVICE, OPENAPI_TAGS, SERVER, UNSORTED
from main import app


def operations():
    for path, methods in app.openapi()["paths"].items():
        for method, operation in methods.items():
            yield path, method.upper(), operation


def test_every_api_is_in_exactly_one_known_group():
    known = {tag["name"] for tag in OPENAPI_TAGS}
    for path, method, operation in operations():
        assert len(operation["tags"]) == 1 and operation["tags"][0] in known, (method, path)
        assert operation["tags"] != [UNSORTED]


def test_device_admin_and_app_groups():
    tags = {(method, path): operation["tags"][0] for path, method, operation in operations()}
    device = [key for key, tag in tags.items() if tag == DEVICE]
    assert device == [("PATCH", "/api/v1/state/{device_id}")]
    assert tags[("GET", "/api/v1/state/{device_id}")].startswith("앱 ·")
    assert all(tag == ADMIN for (_, path), tag in tags.items() if path.startswith("/api/v1/admin/"))
    assert tags[("GET", "/health")] == SERVER
    app_tags = {tag for tag in tags.values() if tag.startswith("앱 ·")}
    assert len(app_tags) == 5


def test_device_api_is_still_documented_with_its_key():
    operation = app.openapi()["paths"]["/api/v1/state/{device_id}"]["patch"]
    assert operation["security"] == [{"DeviceKey": []}]
