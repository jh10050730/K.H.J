from pydantic import BaseModel, EmailStr, Field, field_validator

from Schemas.email_code_schema import strip_code_spaces

#로그인 스키마
class loginData(BaseModel):
    password: str = Field(min_length=1, max_length=128)
    email: EmailStr
    # 관리자 2단계: 인증번호를 받을 이메일(code_email_options의 순번). 없으면 목록만 돌려준다.
    code_email_index: int | None = Field(default=None, ge=0, le=9)
    # 자동 로그인: true면 로그인이 90일 유지된다(기본 24시간).
    remember: bool = False


class LoginResponse(BaseModel):
    message: str
    is_admin: bool
    # 관리자는 비밀번호 다음에 이메일 인증번호까지 확인해야 로그인된다(세션은 그때 만든다).
    verification_required: bool = False
    # 관리자 2단계에서 인증번호를 받을 수 있는 이메일(일부 가림). 순번을 code_email_index로 보낸다.
    code_email_options: list[str] = []
    # 인증번호를 실제로 보냈으면 true(이메일을 고른 뒤).
    code_sent: bool = False


class LoginCodeData(BaseModel):
    email: EmailStr
    code: str = Field(min_length=1, max_length=16)
    remember: bool = False

    _strip_code = field_validator("code", mode="before")(strip_code_spaces)
