-- 기존 MySQL 스키마(2026-11-28 이전)를 ERD 반영 스키마로 올린다.
-- 새로 설치하는 DB는 scripts/db.py init 또는 database/schema.sql을 쓰면 되고, 이 파일은 필요 없다.
--
-- 적용 전 확인: 학번이 겹치는 계정이 있으면 UNIQUE 추가가 실패한다.
--   SELECT number, COUNT(*) FROM users GROUP BY number HAVING COUNT(*) > 1;
-- 결과가 있으면 해당 계정의 학번을 먼저 정리한다.
--
-- 적용 후 확인: python scripts/db.py check

-- 1) 로그인 잠금(비밀번호 10회 이상 오입력 시 10분) + 2) 학번 중복 금지
ALTER TABLE users
	ADD COLUMN failed_login_count INTEGER NOT NULL DEFAULT '0',
	ADD COLUMN locked_until DATETIME(6),
	ADD UNIQUE (number);

-- 3) 즐겨찾기 (ERD: Favorite)
CREATE TABLE favorite (
	device_id VARCHAR(24) NOT NULL,
	user_id BINARY(16) NOT NULL,
	PRIMARY KEY (device_id, user_id),
	FOREIGN KEY(device_id) REFERENCES devices (device_id),
	FOREIGN KEY(user_id) REFERENCES users (user_id)
);
