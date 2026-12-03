from datetime import datetime
from uuid import uuid4

from sqlalchemy import BINARY, Integer, String
from sqlalchemy.orm import Mapped, mapped_column

from database.base import Base
from database.types import UTCDateTime


class Users(Base):
    __tablename__ = "users"

    user_id: Mapped[bytes] = mapped_column(
        BINARY(16),
        primary_key=True,
        default=lambda: uuid4().bytes,
    )

    email: Mapped[str] = mapped_column(
            String(255),
            nullable=False,
            unique=True
    )

    password_hash: Mapped[str] = mapped_column(
            String(255),
            nullable=False,
            unique=True
    )

    name: Mapped[str] = mapped_column(
        String(24),
        nullable=False
    )

    # ERD: 학번(number)은 UN(유니크)
    number: Mapped[str] = mapped_column(
        String(4),
        nullable=False,
        unique=True,
    )

    # 비밀번호 연속 오입력 횟수와 로그인 잠금 해제 시각 (요구사항: 10회 이상 오입력 시 10분 잠금)
    failed_login_count: Mapped[int] = mapped_column(
        Integer,
        nullable=False,
        default=0,
        server_default="0",
    )

    locked_until: Mapped[datetime | None] = mapped_column(UTCDateTime)

    # 성별(male·female). 앱은 남자면 남자 세탁실만, 여자면 여자 세탁실만 보여 준다.
    # 성별을 받기 전에 가입한 계정은 비어 있다(앱에서 프로필로 정할 수 있다).
    gender: Mapped[str | None] = mapped_column(String(8))
