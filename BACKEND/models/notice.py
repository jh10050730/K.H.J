from datetime import datetime
from uuid import uuid4

from sqlalchemy import BINARY, Boolean, ForeignKey, LargeBinary, String, Text
from sqlalchemy.dialects.mysql import MEDIUMBLOB
from sqlalchemy.orm import Mapped, deferred, mapped_column

from database.base import Base
from database.types import UTCDateTime


class Notice(Base):
    __tablename__ = "notice"
    id: Mapped[bytes] = mapped_column(BINARY(16), primary_key=True, default=lambda: uuid4().bytes)
    author_id: Mapped[bytes | None] = mapped_column(BINARY(16), ForeignKey("users.user_id", ondelete="SET NULL"))
    title: Mapped[str] = mapped_column(String(200))
    content: Mapped[str] = mapped_column(Text)
    pinned: Mapped[bool] = mapped_column(Boolean, default=False)
    # 공지 사진(선택). 형식이 있을 때만 사진이 있다. 사진 자체는 목록에서 읽지 않도록 미뤄 읽는다.
    image_type: Mapped[str | None] = mapped_column(String(32), nullable=True)
    image: Mapped[bytes | None] = deferred(mapped_column(LargeBinary().with_variant(MEDIUMBLOB(), "mysql"), nullable=True))
    created_at: Mapped[datetime] = mapped_column(UTCDateTime)
    updated_at: Mapped[datetime] = mapped_column(UTCDateTime)
