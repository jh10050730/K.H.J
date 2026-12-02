"""앱 알림 탭: 내가 받은 알림 이력."""
from uuid import UUID

from fastapi import APIRouter, Depends, Query
from sqlalchemy import select
from sqlalchemy.orm import Session

from auth.auth_session import get_current_user
from database.connection import Create_db
from models.notification import Notification
from models.users import Users
from services.common import iso

router_notifications = APIRouter()


@router_notifications.get("/api/v1/notifications", summary="내 알림 이력 (최신순)")
def list_notifications(limit: int = Query(50, ge=1, le=100), db: Session = Depends(Create_db),
                       user: Users = Depends(get_current_user)):
    rows = db.scalars(select(Notification).where(Notification.user_id == user.user_id)
                      .order_by(Notification.created_at.desc()).limit(limit)).all()
    return [{"id": str(UUID(bytes=row.id)), "type": row.type, "device_id": row.device_id, "state": row.state,
             "title": row.title, "body": row.body, "created_at": iso(row.created_at)} for row in rows]
