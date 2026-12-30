from pathlib import Path
from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.responses import JSONResponse
from sqlalchemy.exc import DBAPIError, SQLAlchemyError
import logging

from api.v1.endpoints.update_state import router_dev
from api.v1.endpoints.login import router_login
from api.v1.endpoints.signup import router_signup
from api.v1.endpoints.load_state import router_load_state
from api.v1.endpoints.logout import router_logout
from api.v1.endpoints.email_contify import router_email
from api.v1.endpoints.password import router_password
from api.v1.endpoints.subscribe import router_subscribe
from api.v1.endpoints.account import router_account
from api.v1.endpoints.devices import router_devices
from api.v1.endpoints.notices import router_notices
from api.v1.endpoints.inquiries import router_inquiries
from api.v1.endpoints.info import router_info
from api.v1.endpoints.favorites import router_favorites
from api.v1.endpoints.push_tokens import router_push_tokens
from api.v1.endpoints.notifications import router_notifications
from api.docs import DESCRIPTION, OPENAPI_TAGS, group_routes, install_response_docs

logger = logging.getLogger(__name__)


@asynccontextmanager
async def lifespan(_app):
    # 배포 때 운영 DB에 빠진 칸(예: users.gender)을 더한다. database/auto_migrate.py 참고.
    from database.auto_migrate import run_on_startup
    from database.connection import engine
    from services import startup_seed
    run_on_startup(engine)
    # SEED_LAYOUT/DEVICE_KEYS가 있으면 건조기 배치와 ESP32 키를 넣는다(셸 없는 Render용).
    startup_seed.run_on_startup(engine)
    yield

#--------------------------------
#API 호출
app = FastAPI(title="K.H.J 건조기 API", description=DESCRIPTION, openapi_tags=OPENAPI_TAGS,
              lifespan=lifespan)


#기능 api 호출 (/docs 그룹은 붙이기 전에 정한다)
for router in (router_dev, router_login, router_signup, router_load_state, router_logout, router_email,
               router_password, router_subscribe, router_account, router_devices, router_notices,
               router_inquiries, router_info, router_favorites, router_push_tokens,
               router_notifications):
    group_routes(router)
    app.include_router(router)


@app.exception_handler(SQLAlchemyError)
async def database_error(request, error):
    if isinstance(error, DBAPIError):
        args = getattr(error.orig, "args", ())
        code = args[0] if args and type(args[0]) is int else None
        logger.warning("Database request failed (%s, driver code %s).", type(error).__name__, code)
    else:
        logger.warning("Database request failed (%s).", type(error).__name__)
    return JSONResponse(status_code=503, content={"detail": "데이터베이스 요청을 처리하지 못했습니다. 잠시 후 다시 시도해 주세요."})

#기본 url 들어갈시 표시
@app.post("", include_in_schema=False)
@app.post("/")
def main_page():
    return "Hello! This is the main page of Team-J.H.Y!"


# 배포된 코드의 main 커밋 번호. GitHub Actions가 deploy-backend 브랜치에 VERSION 파일로 넣는다.
_VERSION_FILE = Path(__file__).resolve().parent / "VERSION"
VERSION = _VERSION_FILE.read_text(encoding="utf-8").strip() if _VERSION_FILE.exists() else "dev"


@app.get("/health")
def health():
    return {"status": "ok", "version": VERSION}


group_routes(app)  # 앱 자체 라우트(/, /health)
install_response_docs(app)
