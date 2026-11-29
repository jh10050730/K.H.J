-- 장치 인증키(X-Device-Key) 추가. 001을 적용한 DB에 이어서 적용한다.
-- 새로 설치하는 DB는 scripts/db.py init 또는 database/schema.sql을 쓰면 되고, 이 파일은 필요 없다.
--
-- 주의: 적용하면 키가 없는 기존 장치는 상태를 보낼 수 없다(401).
-- 적용 직후 장치마다 키를 발급해 ESP32에 설정한다.
--   관리자 API: POST /api/v1/admin/devices/{device_id}/key
--   또는 서버에서: python scripts/manage.py rotate-key <device_id>
--
-- 적용 후 확인: python scripts/db.py check

ALTER TABLE devices
	ADD COLUMN device_key_hash VARCHAR(64);
