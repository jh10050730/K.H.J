-- 회원 성별(male·female). 005까지 적용한 DB에 이어서 적용한다.
-- 서버가 시작할 때 database/auto_migrate.py가 이 칸이 없으면 자동으로 더하므로,
-- Render 배포만 해도 적용된다(AUTO_MIGRATE=0이면 직접 실행).
-- 새로 설치하는 DB는 scripts/db.py init 또는 database/schema.sql을 쓰면 되고, 이 파일은 필요 없다.
--
-- 적용 후 확인: python scripts/db.py check

ALTER TABLE users ADD COLUMN gender VARCHAR(8);
