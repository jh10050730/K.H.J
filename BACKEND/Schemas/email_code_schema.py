import re

from pydantic import BaseModel, EmailStr, Field, field_validator


def strip_code_spaces(value):
    """메일에서 복사해 붙인 인증번호에 섞인 공백·줄바꿈을 지운다."""
    return re.sub(r"\s+", "", value) if isinstance(value, str) else value


#이메일 인증 번호 스키마
class email_code_schema(BaseModel):
    email: EmailStr
    code: str = Field(pattern=r"^[0-9]{6}$")

    _strip_code = field_validator("code", mode="before")(strip_code_spaces)
