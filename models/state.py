from datetime import datetime

from sqlalchemy import Double, ForeignKey, Integer, String, func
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
        server_default=func.now(),
    )

    elapsed_seconds: Mapped[int | None] = mapped_column(Integer)
    remaining_seconds: Mapped[int | None] = mapped_column(Integer)
    progress: Mapped[float | None] = mapped_column(Double)
    sensor_error: Mapped[str | None] = mapped_column(String(255))
