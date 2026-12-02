"""API 문서(/docs) 그룹: 앱, 관리자, 장치(ESP32), 서버 API를 나눠 보여 준다."""
from fastapi import APIRouter, FastAPI
from fastapi.routing import APIRoute

APP_AUTH = "앱 · 회원가입/로그인"
APP_ACCOUNT = "앱 · 내 정보"
APP_DRYER = "앱 · 건조기"
APP_BOARD = "앱 · 공지/문의"
APP_INFO = "앱 · 앱 정보"
ADMIN = "관리자"
DEVICE = "장치(ESP32) 전용"
SERVER = "서버"
UNSORTED = "미분류"

DESCRIPTION = """
기숙사 건조기 상태 API입니다.

- **앱:** `앱 ·`으로 시작하는 그룹만 사용합니다. 로그인(`POST /api/v1/users/login`)에 성공하면
  `session_id` 쿠키가 발급되며, 🔒 표시된 API는 이 쿠키를 붙여 호출합니다.
- **관리자:** 관리자 계정으로 로그인한 쿠키가 필요합니다.
- **장치(ESP32) 전용:** 건조기가 상태를 보내는 API입니다. `X-Device-Key`가 필요하며 **앱에서는 호출하지 않습니다.**
"""

OPENAPI_TAGS = [
    {"name": APP_AUTH, "description": "인증 메일, 회원가입, 로그인·로그아웃, 비밀번호 찾기·변경"},
    {"name": APP_ACCOUNT, "description": "내 정보 조회·수정·탈퇴, 푸시 알림 토큰 등록·해제, 받은 알림 이력 (로그인 쿠키 필요)"},
    {"name": APP_DRYER, "description": "건조기 목록·상태 조회, 즐겨찾기, 알림 구독·내 구독 목록"},
    {"name": APP_BOARD, "description": "공지 조회, 문의 작성·조회"},
    {"name": APP_INFO, "description": "앱 버전, 상태 새로고침 간격 등"},
    {"name": ADMIN, "description": "관리자 계정 전용. 일반 사용자는 403입니다."},
    {"name": DEVICE, "description": "건조기(ESP32)가 상태를 보낼 때 쓰는 API입니다. "
                                    "`X-Device-Key` 헤더가 필요하며 **앱에서는 호출하지 않습니다.**"},
    {"name": SERVER, "description": "서버 동작 확인용"},
]

_APP_PREFIXES = (
    (APP_AUTH, ("/api/v1/signup/", "/api/v1/check/", "/api/v1/users/signup", "/api/v1/users/login",
                "/api/v1/logout", "/api/v1/forget/", "/api/v1/change/")),
    (APP_ACCOUNT, ("/api/v1/users/me", "/api/v1/push-tokens", "/api/v1/notifications")),
    (APP_DRYER, ("/api/v1/devices", "/api/v1/state/", "/api/v1/favorites", "/api/v1/faverite",
                 "/api/v1/subscribe/")),
    (APP_BOARD, ("/api/v1/notices", "/api/v1/inquiries")),
    (APP_INFO, ("/api/v1/info",)),
)


def route_tag(path: str, methods: set[str]) -> str:
    if path.startswith("/api/v1/admin/"):
        return ADMIN
    if path == "/api/v1/state/{device_id}" and "PATCH" in methods:
        return DEVICE
    if path in ("/", "/health"):
        return SERVER
    for tag, prefixes in _APP_PREFIXES:
        if path.startswith(prefixes):
            return tag
    return UNSORTED  # 새 API를 추가하면 위 규칙에 넣는다(테스트가 확인).


def group_routes(router: APIRouter | FastAPI) -> None:
    """라우터를 app.include_router() 하기 전에(앱 자체 라우트는 정의한 뒤에) 호출한다."""
    for route in router.routes:
        if isinstance(route, APIRoute):
            route.tags = [route_tag(route.path, route.methods)]
    if isinstance(router, FastAPI):
        router.openapi_schema = None


def _schema_ref(kind, refs: dict) -> dict:
    if kind is str:
        return {"type": "string"}
    if getattr(kind, "__origin__", None) is list:
        return {"type": "array", "items": _schema_ref(kind.__args__[0], refs)}
    return refs[kind]


def install_response_docs(app: FastAPI) -> None:
    """Schemas/responses.py의 응답 형식을 /docs의 200 응답에 넣는다(실제 응답은 바꾸지 않음)."""
    from pydantic import BaseModel
    from pydantic.json_schema import models_json_schema

    from Schemas.responses import RESPONSES

    original = app.openapi

    def openapi() -> dict:
        if app.openapi_schema:
            return app.openapi_schema
        schema = original()
        models, seen = [], set()
        for kind in RESPONSES.values():
            inner = kind.__args__[0] if getattr(kind, "__origin__", None) is list else kind
            if isinstance(inner, type) and issubclass(inner, BaseModel) and inner not in seen:
                seen.add(inner)
                models.append(inner)
        mapping, defs = models_json_schema([(model, "serialization") for model in models],
                                           ref_template="#/components/schemas/{model}")
        components = schema.setdefault("components", {}).setdefault("schemas", {})
        for name, definition in defs.get("$defs", {}).items():
            if name in components and components[name] != definition:
                raise RuntimeError(f"응답 스키마 이름이 요청 스키마와 겹칩니다: {name}")
            components[name] = definition
        refs = {model: mapping[(model, "serialization")] for model in models}
        for (method, path), kind in RESPONSES.items():
            operation = schema["paths"].get(path, {}).get(method.lower())
            if operation is None:
                raise RuntimeError(f"문서화할 API가 없습니다: {method} {path}")
            ok = operation.setdefault("responses", {}).setdefault("200", {"description": "Successful Response"})
            ok["content"] = {"application/json": {"schema": _schema_ref(kind, refs)}}
        return schema

    app.openapi = openapi
