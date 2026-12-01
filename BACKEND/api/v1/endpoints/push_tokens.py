"""앱(Flutter) 푸시 알림용 FCM 토큰 등록·해제."""
from typing import Literal

from fastapi import APIRouter, Depends
from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import delete, select
from sqlalchemy.orm import Session

from auth.auth_session import get_current_user
from database.connection import Create_db
from models.push_token import PushToken
from models.users import Users
from services.common import utcnow

router_push_tokens = APIRouter()

MAX_TOKENS_PER_USER = 10
FcmToken = Field(min_length=20, max_length=512, pattern=r"^[A-Za-z0-9_:\-]+$",
                 description="FirebaseMessaging.instance.getToken()으로 받은 값")


class PushTokenRegister(BaseModel):
    model_config = ConfigDict(extra="forbid")
    token: str = FcmToken
    platform: Literal["android", "ios"] | None = None


class PushTokenRemove(BaseModel):
    model_config = ConfigDict(extra="forbid")
    token: str = FcmToken


@router_push_tokens.post("/api/v1/push-tokens", summary="푸시 알림 토큰 등록 (로그인 후, 토큰이 바뀔 때마다)")
def register_push_token(body: PushTokenRegister, db: Session = Depends(Create_db),
                        user: Users = Depends(get_current_user)):
    row = db.get(PushToken, body.token, with_for_update=True)
    if row is None:
        db.add(PushToken(token=body.token, user_id=user.user_id, platform=body.platform, updated_at=utcnow()))
    else:  # 같은 폰에서 다른 계정으로 로그인하면 새 계정으로 옮긴다.
        row.user_id, row.platform, row.updated_at = user.user_id, body.platform, utcnow()
    db.flush()
    stale = db.scalars(select(PushToken.token).where(PushToken.user_id == user.user_id)
                       .order_by(PushToken.updated_at.desc()).offset(MAX_TOKENS_PER_USER)).all()
    if stale:
        db.execute(delete(PushToken).where(PushToken.token.in_(stale)))
    db.commit()
    return {"success": True, "message": "푸시 알림 토큰 등록 완료"}


@router_push_tokens.delete("/api/v1/push-tokens", summary="푸시 알림 토큰 해제 (로그아웃 직전에 호출)")
def remove_push_token(body: PushTokenRemove, db: Session = Depends(Create_db),
                      user: Users = Depends(get_current_user)):
    db.execute(delete(PushToken).where(PushToken.token == body.token, PushToken.user_id == user.user_id))
    db.commit()
    return {"success": True, "message": "푸시 알림 토큰 해제 완료"}
