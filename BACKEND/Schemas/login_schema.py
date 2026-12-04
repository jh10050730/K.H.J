from pydantic import BaseModel, EmailStr, Field

#로그인 스키마
class loginData(BaseModel):
    password: str = Field(min_length=1, max_length=128)
    email: EmailStr


class LoginResponse(BaseModel):
    message: str
    is_admin: bool
    # 관리자는 비밀번호 다음에 이메일 인증번호까지 확인해야 로그인된다(세션은 그때 만든다).
    verification_required: bool = False


class LoginCodeData(BaseModel):
    email: EmailStr
    code: str = Field(min_length=1, max_length=16)
