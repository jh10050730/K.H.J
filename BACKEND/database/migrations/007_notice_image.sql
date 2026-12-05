-- 공지 사진(선택). 006까지 적용한 DB에 이어서 적용한다.
-- 서버가 시작할 때 database/auto_migrate.py가 이 칸이 없으면 자동으로 더하므로,
-- 배포만 해도 적용된다(AUTO_MIGRATE=0이면 직접 실행).
--
-- 적용 후 확인: python scripts/db.py check

ALTER TABLE notice ADD COLUMN image_type VARCHAR(32);
ALTER TABLE notice ADD COLUMN image MEDIUMBLOB;
