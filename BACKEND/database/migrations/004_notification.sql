-- 앱 알림 탭용 알림 이력 테이블. 003까지 적용한 DB에 이어서 적용한다.
-- 새로 설치하는 DB는 scripts/db.py init 또는 database/schema.sql을 쓰면 되고, 이 파일은 필요 없다.
--
-- 적용 후 확인: python scripts/db.py check

CREATE TABLE notification (
	id BINARY(16) NOT NULL,
	user_id BINARY(16) NOT NULL,
	device_id VARCHAR(24),
	type VARCHAR(20) NOT NULL,
	state VARCHAR(15),
	title VARCHAR(100) NOT NULL,
	body VARCHAR(255) NOT NULL,
	created_at DATETIME(6) NOT NULL,
	PRIMARY KEY (id),
	FOREIGN KEY(user_id) REFERENCES users (user_id),
	FOREIGN KEY(device_id) REFERENCES devices (device_id)
);

CREATE INDEX ix_notification_user_created ON notification (user_id, created_at);
