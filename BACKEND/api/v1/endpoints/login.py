import math
import os
from datetime import timedelta

from fastapi import APIRouter, Depends, HTTPException, Response
from pwdlib import PasswordHash
from pwdlib.exceptions import UnknownHashError
from sqlalchemy import select
from sqlalchemy.orm import Session

from auth.auth_admin import is_admin
from auth.auth_email import consume_email_verification, make_and_send_email_number
from auth.auth_session import create_session
from config import email_domain_allowed, school_email_message
from database.connection import Create_db
from models.users import Users
from Schemas.login_schema import LoginCodeData, LoginResponse, loginData
from services.common import utc, utcnow

router_login = APIRouter()
password_hashing = PasswordHash.recommended()
_dummy_hash = password_hashing.hash("timing-padding-password")
_invalid = "아이디 또는 비밀번호가 올바르지 않습니다. 입력한 정보를 다시 확인해 주세요."


def admin_login_code_required() -> bool:
    """관리자 로그인에 이메일 인증번호를 요구할지(기본 켜짐). ADMIN_LOGIN_EMAIL_CODE=0이면 끈다."""
    return os.getenv("ADMIN_LOGIN_EMAIL_CODE", "1").lower() not in {"0", "false", "no"}


def admin_login_code_emails() -> list[str]:
    """관리자 로그인 인증번호를 받을 주소(쉼표 구분). 비우면 관리자 계정 이메일로 보낸다."""
    return [v.strip().lower() for v in os.getenv("ADMIN_LOGIN_CODE_EMAILS", "").split(",") if v.strip()]


def login_failure_limit() -> int:
    return int(os.getenv("LOGIN_FAILURE_LIMIT", "10"))


def login_lock_minutes() -> int:
    return int(os.getenv("LOGIN_LOCK_MINUTES", "10"))


def locked_error(seconds: float) -> HTTPException:
    seconds = max(1, math.ceil(seconds))
    minutes = math.ceil(seconds / 60)
    return HTTPException(
        429,
        f"비밀번호를 {login_failure_limit()}회 이상 잘못 입력해 로그인이 잠겼습니다. {minutes}분 후 다시 시도해 주세요.",
        headers={"Retry-After": str(seconds)},
    )


def clear_login_failures(user: Users) -> None:
    user.failed_login_count = 0
    user.locked_until = None


def authenticate(login_data: loginData, db: Session) -> Users:
    email = str(login_data.email).lower()
    if not email_domain_allowed(email):
        # 계정이 있는지와 상관없이 같은 응답이라 가입 여부를 알려주지 않는다.
        raise HTTPException(403, school_email_message())
    user = db.scalar(select(Users).where(Users.email == email).with_for_update())
    if user is None:
        password_hashing.verify(login_data.password, _dummy_hash)
        raise HTTPException(401, _invalid)

    now = utcnow()
    if user.locked_until is not None:
        remaining = (utc(user.locked_until) - now).total_seconds()
        if remaining > 0:
            db.rollback()
            raise locked_error(remaining)
        clear_login_failures(user)  # 잠금 시간이 지나면 횟수를 처음부터 다시 센다.

    try:
        valid = password_hashing.verify(login_data.password, user.password_hash)
    except (ValueError, UnknownHashError):
        valid = False

    if not valid:
        user.failed_login_count = (user.failed_login_count or 0) + 1
        if user.failed_login_count >= login_failure_limit():
            user.failed_login_count = 0
            user.locked_until = now + timedelta(minutes=login_lock_minutes())
            db.commit()
            raise locked_error(login_lock_minutes() * 60)
        db.commit()
        raise HTTPException(401, _invalid)

    clear_login_failures(user)  # create_session()이 함께 커밋한다.
    return user


def mask_email(address: str) -> str:
    """jh10050730@gmail.com → jh1*****@gmail.com (누구 주소인지 알아볼 만큼만 보인다)."""
    local, _, domain = address.partition("@")
    return f"{local[:3]}{'*' * 5}@{domain}"


@router_login.post("/api/v1/users/login", summary="관리자·일반 사용자 공통 로그인")
def login(login_data: loginData, response: Response, db: Session = Depends(Create_db)) -> LoginResponse:
    """일반 사용자는 바로 로그인된다.

    관리자는 2단계다. 비밀번호가 맞으면 인증번호를 받을 이메일 목록(code_email_options, 일부 가림)을 돌려준다.
    하나를 골라 code_email_index와 함께 다시 보내면 그 주소로만 인증번호를 보내고, POST /api/v1/users/login/verify로
    확인하면 로그인된다. 목록은 ADMIN_LOGIN_CODE_EMAILS(쉼표 구분), 비어 있으면 관리자 계정 이메일이다.
    """
    user = authenticate(login_data, db)
    if is_admin(user) and admin_login_code_required():
        email = user.email
        db.commit()  # 비밀번호가 맞았으니 실패 횟수 초기화는 저장한다(세션은 아직 만들지 않는다).
        targets = admin_login_code_emails() or [email]
        options = [mask_email(t) for t in targets]
        index = login_data.code_email_index
        if index is None:
            return LoginResponse(message="인증번호를 받을 이메일을 골라 주세요.", is_admin=True,
                                 verification_required=True, code_email_options=options)
        if index >= len(targets):
            raise HTTPException(422, "인증번호를 받을 이메일을 다시 골라 주세요.")
        make_and_send_email_number(email, purpose="admin_login", send_to=[targets[index]])
        return LoginResponse(message=f"{options[index]}(으)로 인증번호를 보냈습니다.", is_admin=True,
                             verification_required=True, code_email_options=options, code_sent=True)
    create_session(user, response, db, remember=login_data.remember)
    return LoginResponse(message="로그인 성공", is_admin=is_admin(user))


_CODE_ERRORS = {"시간 초과": "인증번호 유효 시간이 지났습니다. 다시 로그인해 주세요."}


@router_login.post("/api/v1/users/login/verify", summary="관리자 로그인 2단계: 이메일 인증번호 확인")
def login_verify(data: LoginCodeData, response: Response, db: Session = Depends(Create_db)) -> LoginResponse:
    """비밀번호가 맞은 관리자에게만 인증번호를 보내므로, 맞는 인증번호는 비밀번호까지 확인됐다는 뜻이다."""
    email = str(data.email).lower()
    with consume_email_verification(email, "admin_login", code=data.code.strip()) as result:
        if not result["success"]:
            message = _CODE_ERRORS.get(result.get("message"), "인증번호가 올바르지 않습니다. 다시 확인해 주세요.")
            raise HTTPException(401, message)
        user = db.scalar(select(Users).where(Users.email == email))
        if user is None or not is_admin(user):
            raise HTTPException(401, _invalid)
        create_session(user, response, db, remember=data.remember)
    return LoginResponse(message="로그인 성공", is_admin=True)
