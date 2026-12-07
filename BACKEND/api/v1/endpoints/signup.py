from fastapi import APIRouter, Depends, HTTPException
from pwdlib import PasswordHash
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from auth.auth_email import consume_email_verification
from config import email_domain_allowed, school_email_message
from database.connection import Create_db
from models.users import Users
from Schemas.signup_schema import SignupData

router_signup = APIRouter()
password_hashing = PasswordHash.recommended()


@router_signup.post("/api/v1/users/signup")
def signup(User_data: SignupData, db: Session = Depends(Create_db)):
    email = str(User_data.email).lower()
    if not email_domain_allowed(email):
        raise HTTPException(403, school_email_message())
    if db.scalar(select(Users.user_id).where(Users.email == email)) is not None:
        raise HTTPException(409, "이미 사용중인 이메일입니다.")
    if db.scalar(select(Users.user_id).where(Users.number == User_data.number)) is not None:
        raise HTTPException(409, "이미 등록된 학번입니다.")

    with consume_email_verification(email) as verification:
        if not verification["success"]:
            raise HTTPException(403, "이메일 인증을 먼저 완료해 주세요.")
        db.add(Users(email=email, password_hash=password_hashing.hash(User_data.password),
                     name=User_data.name, number=User_data.number, gender=User_data.gender))
        try:
            db.commit()
        except IntegrityError:
            db.rollback()
            raise HTTPException(409, "이미 사용중인 이메일 또는 학번입니다.") from None

    return {"success": True, "message": "회원가입이 완료되었습니다."}
