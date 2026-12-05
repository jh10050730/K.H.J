"""서버가 시작할 때 빠진 칸만 더하는 작은 자동 마이그레이션.

운영 DB(TiDB)에 직접 접속하지 않고도 배포만으로 새 칸이 생기게 한다.
이미 있는 칸은 건드리지 않고, 테이블을 지우거나 바꾸는 일은 하지 않는다.
끄려면 환경 변수 AUTO_MIGRATE=0.
"""

import logging
import os

from sqlalchemy import inspect, text
from sqlalchemy.engine import Engine

logger = logging.getLogger(__name__)

# (테이블, 칸, 추가할 때 쓰는 정의). database/migrations/의 SQL과 같다.
ADDED_COLUMNS = [
    ("users", "gender", "VARCHAR(8)"),
    ("notice", "image_type", "VARCHAR(32)"),  # 007_notice_image.sql
    ("notice", "image", "MEDIUMBLOB"),
]


def add_missing_columns(engine: Engine) -> list[str]:
    """빠진 칸을 더하고, 더한 칸 이름을 돌려준다."""
    added = []
    inspector = inspect(engine)
    tables = set(inspector.get_table_names())
    for table, column, definition in ADDED_COLUMNS:
        if table not in tables:
            continue  # 테이블이 아직 없으면 init이 만든다.
        names = {c["name"] for c in inspector.get_columns(table)}
        if column in names:
            continue
        with engine.begin() as connection:
            connection.execute(text(f"ALTER TABLE {table} ADD COLUMN {column} {definition}"))
        added.append(f"{table}.{column}")
    return added


def run_on_startup(engine: Engine) -> None:
    if os.getenv("AUTO_MIGRATE", "1") == "0":
        return
    try:
        added = add_missing_columns(engine)
    except Exception as error:  # DB가 잠시 닿지 않아도 서버는 뜬다(요청 때 503).
        logger.warning("Auto migration skipped (%s).", type(error).__name__)
        return
    if added:
        logger.warning("Auto migration added columns: %s", ", ".join(added))
