"""앱 알림 탭: 내가 받은 알림 이력과 읽음 처리."""
from uuid import UUID

from fastapi import APIRouter, Depends, Query
from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import select, update
from sqlalchemy.orm import Session

from auth.auth_session import get_current_user
from database.connection import Create_db
from models.notification import Notification
from models.users import Users
from services.common import iso, utcnow

router_notifications = APIRouter()


class ReadRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    ids: list[UUID] | None = Field(None, max_length=100,
                                   description="읽음 처리할 알림 id. 생략하거나 null이면 내 알림 전부")


@router_notifications.get("/api/v1/notifications", summary="내 알림 이력 (최신순)")
def list_notifications(limit: int = Query(50, ge=1, le=100), db: Session = Depends(Create_db),
                       user: Users = Depends(get_current_user)):
    rows = db.scalars(select(Notification).where(Notification.user_id == user.user_id)
                      .order_by(Notification.created_at.desc()).limit(limit)).all()
    return [{"id": str(UUID(bytes=row.id)), "type": row.type, "device_id": row.device_id, "state": row.state,
             "title": row.title, "body": row.body, "read": row.read_at is not None,
             "created_at": iso(row.created_at)} for row in rows]


@router_notifications.post("/api/v1/notifications/read", summary="알림 읽음 처리 (ids 생략 시 전부)")
def read_notifications(body: ReadRequest | None = None, db: Session = Depends(Create_db),
                       user: Users = Depends(get_current_user)):
    query = update(Notification).where(Notification.user_id == user.user_id, Notification.read_at.is_(None))
    if body is not None and body.ids is not None:
        query = query.where(Notification.id.in_([value.bytes for value in body.ids]))
    updated = db.execute(query.values(read_at=utcnow())).rowcount
    db.commit()
    return {"success": True, "updated": updated}
