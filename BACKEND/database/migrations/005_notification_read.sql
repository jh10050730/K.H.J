-- 알림 읽음 상태. 004까지 적용한 DB에 이어서 적용한다.
-- 새로 설치하는 DB는 scripts/db.py init 또는 database/schema.sql을 쓰면 되고, 이 파일은 필요 없다.
--
-- 적용 후 확인: python scripts/db.py check

ALTER TABLE notification ADD COLUMN read_at DATETIME(6);
