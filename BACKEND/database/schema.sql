CREATE TABLE devices (
	device_id VARCHAR(24) NOT NULL,
	device_name VARCHAR(24) NOT NULL,
	device_key_hash VARCHAR(64),
	PRIMARY KEY (device_id),
	UNIQUE (device_name)
);

CREATE TABLE users (
	user_id BINARY(16) NOT NULL,
	email VARCHAR(255) NOT NULL,
	password_hash VARCHAR(255) NOT NULL,
	name VARCHAR(24) NOT NULL,
	number VARCHAR(4) NOT NULL,
	failed_login_count INTEGER NOT NULL DEFAULT '0',
	locked_until DATETIME(6),
	gender VARCHAR(8),
	PRIMARY KEY (user_id),
	UNIQUE (email),
	UNIQUE (password_hash),
	UNIQUE (number)
);

CREATE TABLE favorite (
	device_id VARCHAR(24) NOT NULL,
	user_id BINARY(16) NOT NULL,
	PRIMARY KEY (device_id, user_id),
	FOREIGN KEY(device_id) REFERENCES devices (device_id),
	FOREIGN KEY(user_id) REFERENCES users (user_id)
);

CREATE TABLE inquiry (
	id BINARY(16) NOT NULL,
	user_id BINARY(16) NOT NULL,
	device_id VARCHAR(24),
	error_type VARCHAR(64) NOT NULL,
	title VARCHAR(200) NOT NULL,
	content TEXT NOT NULL,
	status VARCHAR(16) NOT NULL,
	created_at DATETIME(6) NOT NULL,
	updated_at DATETIME(6) NOT NULL,
	PRIMARY KEY (id),
	FOREIGN KEY(user_id) REFERENCES users (user_id) ON DELETE CASCADE,
	FOREIGN KEY(device_id) REFERENCES devices (device_id)
);

CREATE INDEX ix_inquiry_status_created ON inquiry (status, created_at);

CREATE TABLE notice (
	id BINARY(16) NOT NULL,
	author_id BINARY(16),
	title VARCHAR(200) NOT NULL,
	content TEXT NOT NULL,
	pinned BOOL NOT NULL,
	image_type VARCHAR(32),
	image MEDIUMBLOB,
	created_at DATETIME(6) NOT NULL,
	updated_at DATETIME(6) NOT NULL,
	PRIMARY KEY (id),
	FOREIGN KEY(author_id) REFERENCES users (user_id) ON DELETE SET NULL
);

CREATE TABLE notification (
	id BINARY(16) NOT NULL,
	user_id BINARY(16) NOT NULL,
	device_id VARCHAR(24),
	type VARCHAR(20) NOT NULL,
	state VARCHAR(15),
	title VARCHAR(100) NOT NULL,
	body VARCHAR(255) NOT NULL,
	created_at DATETIME(6) NOT NULL,
	read_at DATETIME(6),
	PRIMARY KEY (id),
	FOREIGN KEY(user_id) REFERENCES users (user_id),
	FOREIGN KEY(device_id) REFERENCES devices (device_id)
);

CREATE INDEX ix_notification_user_created ON notification (user_id, created_at);

CREATE TABLE push_token (
	token VARCHAR(512) NOT NULL,
	user_id BINARY(16) NOT NULL,
	platform VARCHAR(10),
	updated_at DATETIME(6) NOT NULL,
	PRIMARY KEY (token),
	FOREIGN KEY(user_id) REFERENCES users (user_id)
);

CREATE INDEX ix_push_token_user ON push_token (user_id);

CREATE TABLE session (
	session_id VARCHAR(255) NOT NULL,
	user_id BINARY(16) NOT NULL,
	created_at DATETIME(6) NOT NULL DEFAULT (CURRENT_TIMESTAMP),
	expired_at DATETIME(6) NOT NULL,
	purpose VARCHAR(16) NOT NULL DEFAULT 'login',
	password_verified_at DATETIME(6),
	PRIMARY KEY (session_id),
	FOREIGN KEY(user_id) REFERENCES users (user_id)
);

CREATE TABLE state (
	device_id VARCHAR(24) NOT NULL,
	state VARCHAR(16) NOT NULL DEFAULT 'not_used',
	updated_at DATETIME(6) NOT NULL DEFAULT (CURRENT_TIMESTAMP),
	unavailable BOOL NOT NULL DEFAULT false,
	unavailable_reason VARCHAR(255),
	last_seen_at DATETIME(6),
	sensor_error VARCHAR(255),
	PRIMARY KEY (device_id),
	FOREIGN KEY(device_id) REFERENCES devices (device_id)
);

CREATE TABLE state_log (
	state_log_id BIGINT NOT NULL AUTO_INCREMENT,
	device_id VARCHAR(24) NOT NULL,
	state VARCHAR(15) NOT NULL DEFAULT 'not_used',
	created_at DATETIME(6) NOT NULL DEFAULT (CURRENT_TIMESTAMP),
	unavailable_reason VARCHAR(255),
	PRIMARY KEY (state_log_id),
	FOREIGN KEY(device_id) REFERENCES devices (device_id)
);

CREATE INDEX ix_state_log_device_time_state ON state_log (device_id, created_at, state);

CREATE TABLE subscribe (
	device_id VARCHAR(24) NOT NULL,
	user_id BINARY(16) NOT NULL,
	PRIMARY KEY (device_id, user_id),
	FOREIGN KEY(device_id) REFERENCES devices (device_id),
	FOREIGN KEY(user_id) REFERENCES users (user_id)
);

CREATE INDEX ix_subscribe_user_device ON subscribe (user_id, device_id);

CREATE TABLE subscribe_log (
	id BINARY(16) NOT NULL,
	device_id VARCHAR(24) NOT NULL,
	user_id BINARY(16) NOT NULL,
	created_at DATETIME NOT NULL DEFAULT now(),
	state VARCHAR(15) NOT NULL DEFAULT 'not_subscribed',
	PRIMARY KEY (id),
	FOREIGN KEY(device_id) REFERENCES devices (device_id),
	FOREIGN KEY(user_id) REFERENCES users (user_id)
);
