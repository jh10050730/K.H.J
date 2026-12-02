from datetime import datetime
from uuid import uuid4

from sqlalchemy import BINARY, ForeignKey, Index, String
from sqlalchemy.orm import Mapped, mapped_column

from database.base import Base
from database.types import UTCDateTime


class Notification(Base):
    """사용자에게 보낸 알림 이력(앱 알림 탭). 푸시가 꺼져 있거나 실패해도 기록한다."""
    __tablename__ = "notification"
    __table_args__ = (Index("ix_notification_user_created", "user_id", "created_at"),)

    id: Mapped[bytes] = mapped_column(BINARY(16), primary_key=True, default=lambda: uuid4().bytes)
    user_id: Mapped[bytes] = mapped_column(BINARY(16), ForeignKey("users.user_id"), nullable=False)
    device_id: Mapped[str | None] = mapped_column(String(24), ForeignKey("devices.device_id"))
    type: Mapped[str] = mapped_column(String(20), nullable=False)
    state: Mapped[str | None] = mapped_column(String(15))
    title: Mapped[str] = mapped_column(String(100), nullable=False)
    body: Mapped[str] = mapped_column(String(255), nullable=False)
    created_at: Mapped[datetime] = mapped_column(UTCDateTime, nullable=False)
    read_at: Mapped[datetime | None] = mapped_column(UTCDateTime)
