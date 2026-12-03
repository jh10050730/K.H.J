from fastapi import APIRouter, Depends, HTTPException, Response
from pwdlib import PasswordHash
from sqlalchemy import delete, select, update
from sqlalchemy.orm import Session

from auth.auth_admin import is_admin
from auth.auth_email import clear_email_verifications
from auth.auth_session import get_current_user
from database.connection import Create_db
from models.favorite import Favorite
from models.notification import Notification
from models.push_token import PushToken
from models.inquiry import Inquiry
from models.notice import Notice
from models.session_model import Session_Model
from models.subscribe import Subscribe
from models.subscribe_log import Subscribe_log
from models.users import Users
from Schemas.application import ProfilePatch
from Schemas.auth_password import password_schema
from services.common import uid

router_account = APIRouter()
password_hashing = PasswordHash.recommended()


def lock_user(db: Session, user: Users) -> Users:
    current = db.scalar(select(Users).where(Users.user_id == user.user_id)
                        .with_for_update().execution_options(populate_existing=True))
    if current is None:
        raise HTTPException(401, "유효하지 않거나 만료된 세션입니다.")
    return current


def profile_view(user: Users) -> dict:
    return {"user_id": uid(user.user_id), "email": user.email, "name": user.name,
            "number": user.number, "gender": user.gender, "is_admin": is_admin(user)}


@router_account.get("/api/v1/users/me")
def profile(user: Users = Depends(get_current_user)):
    return profile_view(user)


@router_account.patch("/api/v1/users/me")
def update_profile(data: ProfilePatch, db: Session = Depends(Create_db), user: Users = Depends(get_current_user)):
    user = lock_user(db, user)
    if data.name is not None:
        user.name = data.name
    if data.number is not None and data.number != user.number:
        taken = db.scalar(select(Users.user_id).where(Users.number == data.number, Users.user_id != user.user_id))
        if taken is not None:
            raise HTTPException(409, "이미 등록된 학번입니다.")
        user.number = data.number
    # 성별은 회원가입 때 정하고 바꿀 수 없다. 성별 도입 전 가입자(null)만 한 번 정할 수 있다.
    if data.gender is not None and data.gender != user.gender:
        if user.gender is not None:
            raise HTTPException(409, "성별은 가입할 때 정한 뒤에는 바꿀 수 없습니다.")
        user.gender = data.gender
    db.commit()
    return profile_view(user)


@router_account.delete("/api/v1/users/me")
def delete_account(data: password_schema, response: Response, db: Session = Depends(Create_db),
                   user: Users = Depends(get_current_user)):
    user = lock_user(db, user)
    if not password_hashing.verify(data.password, user.password_hash):
        raise HTTPException(403, "비밀번호가 일치하지 않습니다.")
    user_id, email = user.user_id, user.email
    for model in (Inquiry, Subscribe_log, Subscribe, Favorite, PushToken, Notification, Session_Model):
        db.execute(delete(model).where(model.user_id == user_id))
    db.execute(update(Notice).where(Notice.author_id == user_id).values(author_id=None))
    db.delete(user)
    db.commit()
    clear_email_verifications(email)
    response.delete_cookie("session_id", path="/")
    response.delete_cookie("Session_id", path="/")
    return {"success": True, "message": "회원탈퇴가 완료되었습니다."}
