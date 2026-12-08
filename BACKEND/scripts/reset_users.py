"""관리자 계정만 남기고 나머지 계정과 그 계정의 기록을 지운다.

    python scripts/reset_users.py          # 지울 계정 수와 남길 관리자만 보여 준다(아무것도 지우지 않음)
    python scripts/reset_users.py --yes    # 실제로 지운다

관리자는 서버 환경 변수 ADMIN_EMAILS(쉼표 구분)에 적힌 이메일이다. 앱과 같은 .env를 읽으므로
학교 서버에서 BACKEND 폴더 안에서 실행하면 그 서버의 DB와 관리자 목록을 그대로 쓴다.
ADMIN_EMAILS가 비어 있거나, DB에 관리자 계정이 하나도 없으면 아무것도 지우지 않고 멈춘다.

함께 지우는 것: 로그인 세션, 푸시 토큰, 알림 신청·신청 기록, 즐겨찾기, 알림 내역, 문의.
건조기·상태 기록·공지는 남긴다(지운 계정이 쓴 공지는 작성자만 비운다).
"""

import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from sqlalchemy import delete, func, select, update  # noqa: E402

from config import admin_emails  # noqa: E402
from database.connection import SessionLocal, engine  # noqa: E402
from models.favorite import Favorite  # noqa: E402
from models.inquiry import Inquiry  # noqa: E402
from models.notice import Notice  # noqa: E402
from models.notification import Notification  # noqa: E402
from models.push_token import PushToken  # noqa: E402
from models.session_model import Session_Model  # noqa: E402
from models.subscribe import Subscribe  # noqa: E402
from models.subscribe_log import Subscribe_log  # noqa: E402
from models.users import Users  # noqa: E402

# 사용자를 가리키는 표. 사용자보다 먼저 지운다.
USER_TABLES = [Session_Model, PushToken, Subscribe, Subscribe_log, Favorite, Notification, Inquiry]


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--yes", action="store_true", help="실제로 지운다(없으면 미리 보기만)")
    args = parser.parse_args()

    admins = admin_emails()
    if not admins:
        raise SystemExit("ADMIN_EMAILS가 비어 있어 관리자를 알 수 없습니다. 아무것도 지우지 않았습니다.")

    print(f"DB: {engine.url.render_as_string(hide_password=True)}")
    with SessionLocal() as db:
        kept = db.scalars(select(Users.email).where(func.lower(Users.email).in_(admins))).all()
        if not kept:
            raise SystemExit("DB에 ADMIN_EMAILS의 관리자 계정이 하나도 없습니다. 아무것도 지우지 않았습니다.")
        targets = select(Users.user_id).where(func.lower(Users.email).not_in(admins))
        count = db.scalar(select(func.count()).select_from(targets.subquery()))
        print(f"남길 관리자 {len(kept)}명: {', '.join(sorted(kept))}")
        print(f"지울 계정 {count}명")
        if not args.yes:
            print("미리 보기만 했습니다. 실제로 지우려면 --yes를 붙여 다시 실행하세요.")
            return
        ids = db.scalars(targets).all()
        if not ids:
            print("지울 계정이 없습니다.")
            return
        for table in USER_TABLES:
            removed = db.execute(delete(table).where(table.user_id.in_(ids))).rowcount
            print(f"  {table.__tablename__}: {removed}건 삭제")
        db.execute(update(Notice).where(Notice.author_id.in_(ids)).values(author_id=None))
        removed = db.execute(delete(Users).where(Users.user_id.in_(ids))).rowcount
        db.commit()
        print(f"  users: {removed}명 삭제. 완료했습니다.")


if __name__ == "__main__":
    main()
