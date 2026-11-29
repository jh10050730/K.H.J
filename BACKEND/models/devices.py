from sqlalchemy import String
from sqlalchemy.orm import Mapped, mapped_column

from database.base import Base


class Devices(Base):
    __tablename__ = "devices"

    device_id: Mapped[str] = mapped_column(
        String(24),
        primary_key=True,
    )

    device_name: Mapped[str] = mapped_column(
            String(24),
            unique=True,
            nullable=False,
    )

    # 장치 인증키의 SHA-256 해시. 원문 키는 발급할 때 한 번만 보여 주고 저장하지 않는다.
    # 키가 없는 장치는 상태를 보낼 수 없다.
    device_key_hash: Mapped[str | None] = mapped_column(String(64))
