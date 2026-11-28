from datetime import datetime

from sqlalchemy import Boolean, ForeignKey, String, false, text
from sqlalchemy.orm import Mapped, mapped_column

from database.base import Base
from database.types import UTCDateTime


class State(Base):
    __tablename__ = "state"

    device_id: Mapped[str] = mapped_column(
        String(24),
        ForeignKey("devices.device_id"),
        primary_key=True,
    )

    state: Mapped[str] = mapped_column(
        String(16),
        nullable=False,
        server_default="not_used",
    )

    updated_at: Mapped[datetime] = mapped_column(
        UTCDateTime,
        nullable=False,
        server_default=text("(CURRENT_TIMESTAMP)"),
    )

    unavailable: Mapped[bool] = mapped_column(Boolean, server_default=false())
    unavailable_reason: Mapped[str | None] = mapped_column(String(255))
    last_seen_at: Mapped[datetime | None] = mapped_column(UTCDateTime)
    sensor_error: Mapped[str | None] = mapped_column(String(255))
