from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.orm import Session

from auth.auth_email import check_email_number, make_and_send_email_number
from config import email_domain_allowed, school_email_message
from database.connection import Create_db
from models.users import Users
from Schemas.auth_email_schema import auth_email_schema
from Schemas.email_code_schema import email_code_schema

router_email = APIRouter()


@router_email.post("/api/v1/signup/email")
def signup_email_contify(user_email: auth_email_schema, db: Session = Depends(Create_db)):
    email = str(user_email.email).lower()
    if not email_domain_allowed(email):
        raise HTTPException(403, school_email_message())
    if db.scalar(select(Users.user_id).where(Users.email == email)) is not None:
        raise HTTPException(409, "이미 사용중인 이메일입니다.")
    return make_and_send_email_number(email)


@router_email.post("/api/v1/check/email_code")
def email_code_check(user_code: email_code_schema):
    return check_email_number(user_code.email, user_code.code)
