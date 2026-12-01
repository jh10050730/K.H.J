from datetime import datetime

from sqlalchemy import BINARY, ForeignKey, Index, String
from sqlalchemy.orm import Mapped, mapped_column

from database.base import Base
from database.types import UTCDateTime


class PushToken(Base):
    """앱(Flutter)의 FCM 등록 토큰. 한 사용자가 여러 기기를 쓸 수 있고, 토큰은 기기마다 하나다."""
    __tablename__ = "push_token"
    __table_args__ = (Index("ix_push_token_user", "user_id"),)

    token: Mapped[str] = mapped_column(String(512), primary_key=True)
    user_id: Mapped[bytes] = mapped_column(BINARY(16), ForeignKey("users.user_id"), nullable=False)
    platform: Mapped[str | None] = mapped_column(String(10))
    updated_at: Mapped[datetime] = mapped_column(UTCDateTime, nullable=False)
