# 실제 MySQL 스키마

2026-11-18 로컬 jhy_development, 마이그레이션 0004 기준입니다. 서비스 테이블 16개와 버전 관리 테이블 alembic_version 1개가 있습니다.

login_attempt, device_runtime, device_credential, telemetry_event, drying_cycle, cycle_user를 제거했습니다.
session.password_verified_at, user_settings.theme, user_settings.vibration_enabled, user_settings.uncollected, notification.cycle_id를 제거했습니다.
ESP32가 보고한 상태와 선택적인 시간·진행률은 state에 저장합니다. favorite는 이전에 보존한 기존 테이블입니다.

## devices

| 컬럼 | 타입 | NULL 허용 | DB 기본값 | PK |
|---|---|---|---|---|
| device_id | VARCHAR(24) | 불가 | 없음 | O |
| device_name | VARCHAR(24) | 불가 | 없음 |  |

- UNIQUE `device_name` (`device_name`)

## email_verification

| 컬럼 | 타입 | NULL 허용 | DB 기본값 | PK |
|---|---|---|---|---|
| email | VARCHAR(255) | 불가 | 없음 | O |
| purpose | VARCHAR(16) | 불가 | 없음 | O |
| code_hash | VARCHAR(64) | 불가 | 없음 |  |
| expires_at | DATETIME | 불가 | 없음 |  |
| sent_at | DATETIME | 불가 | 없음 |  |
| attempts | INTEGER | 불가 | 없음 |  |
| verified_at | DATETIME | 허용 | 없음 |  |


## favorite

| 컬럼 | 타입 | NULL 허용 | DB 기본값 | PK |
|---|---|---|---|---|
| device_id | VARCHAR(24) | 불가 | 없음 | O |
| user_id | BINARY(16) | 불가 | 없음 | O |

- FK `device_id` → `devices.device_id`
- FK `user_id` → `users.user_id`
- INDEX `user_id` (`user_id`)

## inquiry

| 컬럼 | 타입 | NULL 허용 | DB 기본값 | PK |
|---|---|---|---|---|
| id | BINARY(16) | 불가 | 없음 | O |
| user_id | BINARY(16) | 불가 | 없음 |  |
| device_id | VARCHAR(24) | 허용 | 없음 |  |
| error_type | VARCHAR(64) | 불가 | 없음 |  |
| title | VARCHAR(200) | 불가 | 없음 |  |
| content | TEXT | 불가 | 없음 |  |
| status | VARCHAR(16) | 불가 | 없음 |  |
| created_at | DATETIME | 불가 | 없음 |  |
| updated_at | DATETIME | 불가 | 없음 |  |

- FK `device_id` → `devices.device_id`
- FK `user_id` → `users.user_id` ({'ondelete': 'CASCADE'})
- INDEX `device_id` (`device_id`)
- INDEX `ix_inquiry_status_created` (`status, created_at`)
- INDEX `user_id` (`user_id`)

## notice

| 컬럼 | 타입 | NULL 허용 | DB 기본값 | PK |
|---|---|---|---|---|
| id | BINARY(16) | 불가 | 없음 | O |
| author_id | BINARY(16) | 허용 | 없음 |  |
| title | VARCHAR(200) | 불가 | 없음 |  |
| content | TEXT | 불가 | 없음 |  |
| pinned | TINYINT | 불가 | 없음 |  |
| created_at | DATETIME | 불가 | 없음 |  |
| updated_at | DATETIME | 불가 | 없음 |  |

- FK `author_id` → `users.user_id` ({'ondelete': 'SET NULL'})
- INDEX `author_id` (`author_id`)

## notification

| 컬럼 | 타입 | NULL 허용 | DB 기본값 | PK |
|---|---|---|---|---|
| id | BINARY(16) | 불가 | 없음 | O |
| user_id | BINARY(16) | 불가 | 없음 |  |
| device_id | VARCHAR(24) | 불가 | 없음 |  |
| event_key | VARCHAR(128) | 불가 | 없음 |  |
| kind | VARCHAR(16) | 불가 | 없음 |  |
| message | VARCHAR(255) | 불가 | 없음 |  |
| created_at | DATETIME | 불가 | 없음 |  |
| read_at | DATETIME | 허용 | 없음 |  |
| delivered_at | DATETIME | 허용 | 없음 |  |
| delivery_attempts | INTEGER | 불가 | 없음 |  |
| next_attempt_at | DATETIME | 허용 | 없음 |  |

- FK `device_id` → `devices.device_id`
- FK `user_id` → `users.user_id` ({'ondelete': 'CASCADE'})
- INDEX `device_id` (`device_id`)
- INDEX `ix_notification_user_id` (`user_id`)
- UNIQUE `uq_notification_user_event` (`user_id, event_key`)

## push_delivery

| 컬럼 | 타입 | NULL 허용 | DB 기본값 | PK |
|---|---|---|---|---|
| notification_id | BINARY(16) | 불가 | 없음 | O |
| token | VARCHAR(512) | 불가 | 없음 | O |
| delivered_at | DATETIME | 불가 | 없음 |  |

- FK `notification_id` → `notification.id` ({'ondelete': 'CASCADE'})
- FK `token` → `push_token.token` ({'ondelete': 'CASCADE'})
- INDEX `token` (`token`)

## push_token

| 컬럼 | 타입 | NULL 허용 | DB 기본값 | PK |
|---|---|---|---|---|
| token | VARCHAR(512) | 불가 | 없음 | O |
| user_id | BINARY(16) | 불가 | 없음 |  |
| session_id | VARCHAR(255) | 허용 | 없음 |  |

- FK `user_id` → `users.user_id` ({'ondelete': 'CASCADE'})
- FK `session_id` → `session.session_id` ({'ondelete': 'CASCADE'})
- INDEX `ix_push_token_user_id` (`user_id`)
- INDEX `session_id` (`session_id`)

## session

| 컬럼 | 타입 | NULL 허용 | DB 기본값 | PK |
|---|---|---|---|---|
| session_id | VARCHAR(255) | 불가 | 없음 | O |
| user_id | BINARY(16) | 불가 | 없음 |  |
| created_at | DATETIME | 불가 | (now()) |  |
| expired_at | DATETIME | 불가 | 없음 |  |
| purpose | VARCHAR(16) | 불가 | 'login' |  |

- FK `user_id` → `users.user_id`
- INDEX `user_id` (`user_id`)

## state

| 컬럼 | 타입 | NULL 허용 | DB 기본값 | PK |
|---|---|---|---|---|
| device_id | VARCHAR(24) | 불가 | 없음 | O |
| state | VARCHAR(16) | 불가 | 'not_used' |  |
| updated_at | DATETIME | 불가 | (now()) |  |
| elapsed_seconds | INTEGER | 허용 | 없음 |  |
| remaining_seconds | INTEGER | 허용 | 없음 |  |
| progress | DOUBLE | 허용 | 없음 |  |
| sensor_error | VARCHAR(255) | 허용 | 없음 |  |

- FK `device_id` → `devices.device_id`

## state_log

| 컬럼 | 타입 | NULL 허용 | DB 기본값 | PK |
|---|---|---|---|---|
| state_log_id | BIGINT | 불가 | 없음 | O |
| device_id | VARCHAR(24) | 불가 | 없음 |  |
| state | VARCHAR(15) | 불가 | 'not_used' |  |
| created_at | DATETIME | 불가 | (now()) |  |

- FK `device_id` → `devices.device_id`
- INDEX `ix_state_log_device_time_state` (`device_id, created_at, state`)

## subscribe

| 컬럼 | 타입 | NULL 허용 | DB 기본값 | PK |
|---|---|---|---|---|
| device_id | VARCHAR(24) | 불가 | 없음 | O |
| user_id | BINARY(16) | 불가 | 없음 | O |

- FK `device_id` → `devices.device_id`
- FK `user_id` → `users.user_id`
- INDEX `ix_subscribe_user_device` (`user_id, device_id`)

## subscribe_log

| 컬럼 | 타입 | NULL 허용 | DB 기본값 | PK |
|---|---|---|---|---|
| id | BINARY(16) | 불가 | 없음 | O |
| device_id | VARCHAR(24) | 불가 | 없음 |  |
| user_id | BINARY(16) | 불가 | 없음 |  |
| created_at | DATETIME | 불가 | (now()) |  |
| state | VARCHAR(15) | 불가 | 'not_subscribed' |  |

- FK `device_id` → `devices.device_id`
- FK `user_id` → `users.user_id`
- INDEX `device_id` (`device_id`)
- INDEX `user_id` (`user_id`)

## user_profile

| 컬럼 | 타입 | NULL 허용 | DB 기본값 | PK |
|---|---|---|---|---|
| user_id | BINARY(16) | 불가 | 없음 | O |
| image_url | VARCHAR(2048) | 허용 | 없음 |  |

- FK `user_id` → `users.user_id` ({'ondelete': 'CASCADE'})

## user_settings

| 컬럼 | 타입 | NULL 허용 | DB 기본값 | PK |
|---|---|---|---|---|
| user_id | BINARY(16) | 불가 | 없음 | O |
| notifications_enabled | TINYINT | 불가 | 없음 |  |
| completed | TINYINT | 불가 | 없음 |  |
| paused | TINYINT | 불가 | 없음 |  |
| stopped | TINYINT | 불가 | 없음 |  |

- FK `user_id` → `users.user_id` ({'ondelete': 'CASCADE'})

## users

| 컬럼 | 타입 | NULL 허용 | DB 기본값 | PK |
|---|---|---|---|---|
| user_id | BINARY(16) | 불가 | 없음 | O |
| email | VARCHAR(255) | 불가 | 없음 |  |
| password_hash | VARCHAR(255) | 불가 | 없음 |  |
| name | VARCHAR(24) | 불가 | 없음 |  |
| number | VARCHAR(4) | 불가 | 없음 |  |

- UNIQUE `email` (`email`)
- UNIQUE `password_hash` (`password_hash`)
