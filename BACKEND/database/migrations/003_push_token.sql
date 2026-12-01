-- 앱 푸시 알림(FCM) 토큰 테이블. 002까지 적용한 DB에 이어서 적용한다.
-- 새로 설치하는 DB는 scripts/db.py init 또는 database/schema.sql을 쓰면 되고, 이 파일은 필요 없다.
-- 푸시를 보내려면 서버 환경변수 FCM_SERVICE_ACCOUNT_JSON(Firebase 서비스 계정 키 JSON)도 설정한다.
--
-- 적용 후 확인: python scripts/db.py check

CREATE TABLE push_token (
	token VARCHAR(512) NOT NULL,
	user_id BINARY(16) NOT NULL,
	platform VARCHAR(10),
	updated_at DATETIME(6) NOT NULL,
	PRIMARY KEY (token),
	FOREIGN KEY(user_id) REFERENCES users (user_id)
);

CREATE INDEX ix_push_token_user ON push_token (user_id);
