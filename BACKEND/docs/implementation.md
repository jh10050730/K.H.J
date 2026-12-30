# J.H.Y 백엔드 기능과 데이터 구조

이 문서는 현재 백엔드와 MySQL 스키마를 기준으로 한다. 기존 계약의 경로는 [Notion API 명세서](https://app.notion.com/p/3d3324836d4f8004ba5dc6e498a4fbbd)에서 확인할 수 있다.

| 기능 | 서버 동작 |
| --- | --- |
| 공통 로그인과 세션 | 일반 사용자와 관리자가 `POST /api/v1/users/login`을 사용한다. 서버는 `ADMIN_EMAILS`와 로그인 세션으로 관리자 권한을 확인한다. |
| 로그인 잠금 | 비밀번호를 연속 10회 틀리면 10분 동안 `429`와 `Retry-After`를 돌려주고, 잠긴 동안에는 올바른 비밀번호도 거부한다. 로그인에 성공하거나 비밀번호를 바꾸면 횟수를 초기화한다. `LOGIN_FAILURE_LIMIT`, `LOGIN_LOCK_MINUTES`로 조정한다. |
| 가입과 비밀번호 복구 | 이메일과 학번은 계정마다 하나만 쓸 수 있다(이미 쓰는 값은 `409`). 발급·검증 상태를 서버 프로세스 메모리에 저장한다. 가입과 복구의 인증 상태를 분리하고, 코드 만료 5분·재발급 간격 30초·오입력 5회를 적용한다. DB 작업이 성공하면 인증을 소비한다. |
| 프로필과 탈퇴 | `/api/v1/users/me`로 이름·학번·이메일·권한을 조회하고 이름·학번을 수정한다. 탈퇴 시 계정에 연결된 세션·문의·장치 선택 기록을 정리한다. |
| 장치 상태 | `PATCH /api/v1/state/{device_id}`는 `X-Device-Key` 헤더에 그 장치의 인증키가 있어야 한다(없거나 틀리면 `401`, 키가 발급되지 않은 장치도 `401`). 등록된 장치의 상태와 전류·진동 입력을 검증한다. 최신 상태와 마지막 측정·수신 시각을 사용한다. 가동(`used`·`paused`)이 끝나면 서버가 가동 시간으로 판정한다: 40분 미만이면 `stopped`(작동 중단), 40분 이상이면 `completed`(건조 완료). 판정 결과는 다음 가동까지 유지되고, 응답의 `state`는 저장된 상태, `reported_state`는 장치가 보낸 값이다. `RUN_COMPLETE_MINUTES`로 기준을 바꾼다. 본문의 `measured_at`(UTC, 예: `2026-11-29T06:00:00Z`)이 있으면 그 시각으로 기록·판정하므로, 펌웨어가 통신 장애 뒤 밀린 보고를 몰아서 보내도 가동 시간이 맞다. 같은 측정 시각의 재전송은 기록을 늘리지 않고, 최신보다 오래된 측정 시각은 상태를 바꾸지 않는다. |
| 장치 인증키 | 키는 장치마다 하나이며 DB에는 SHA-256 해시만 저장한다. 관리자는 `POST /api/v1/admin/devices/{device_id}/key`로 발급·재발급하고, 응답의 `device_key`는 한 번만 보여 준다. 재발급하면 이전 키는 바로 무효가 된다. 서버 셸에서는 `scripts/manage.py add-device`(등록과 동시에 발급), `rotate-key`를 쓴다. |
| 장치 조회와 점검 | 장치 목록·상세의 상태와 가용 여부를 조회한다. `state`에 장치별 최신 상태와 점검 설정을 보관하고 `state_log`에 상태 변경과 관리자 점검 사유를 기록한다. |
| 건조기 선택·취소 | 기존 구독 경로를 사용해 가동 중 한 건조기를 한 계정이 선택한다. 장치가 유휴·완료·중단 상태로 바뀌면 선택을 해제한다. |
| 즐겨찾기 | `GET /api/v1/favorites`, `POST /api/v1/favorites`(명세 경로 `POST /api/v1/faverite`도 동일), `DELETE /api/v1/favorites/{device_id}`. 로그인한 사용자별로 저장하며 건조기 상태와 무관하게 여러 사용자가 같은 건조기를 추가할 수 있다. 탈퇴 시 함께 삭제한다. |
| 공지·문의 | 공지 조회·관리자 CRUD와 문의 등록·본인 목록·관리자 조회·처리를 제공한다. |
| 푸시 알림(FCM) | 앱이 로그인 후 `POST /api/v1/push-tokens`로 FCM 토큰을 등록하고 로그아웃 직전에 `DELETE /api/v1/push-tokens`로 해제한다. 건조기를 선택(구독)한 사용자는 가동이 끝나 서버가 `completed`(건조 완료)·`stopped`(작동 중단)로 판정하면 등록한 모든 기기로 알림을 받는다. 알림은 장치 보고 응답 뒤에 보내므로 보고가 늦어지지 않고, FCM이 무효라고 한 토큰은 지운다. `FCM_SERVICE_ACCOUNT_JSON`이 없으면 알림만 꺼진다. 같은 내용은 알림 이력(`notification`)에도 남아 `GET /api/v1/notifications`(최신순, 기본 50개·최대 100개)로 조회한다. 푸시가 꺼져 있거나 실패해도 이력은 남고, 푸시 `data.notification_id`가 이력의 `id`와 같다. 읽음 상태는 `POST /api/v1/notifications/read`로 서버에 저장한다. 지금 선택(구독) 중인 건조기는 `GET /api/v1/subscribe/list`로 조회하며, 가동이 끝나면 선택이 풀려 목록에서 빠진다. 앱 연동은 [푸시 알림 안내](push-notifications.md)를 참조한다. |

응답의 시각은 모두 UTC ISO 8601 문자열이고 끝에 `Z`가 붙는다(예: `2026-12-01T11:19:58.073290Z`). 각 API의 응답 형식은 `/docs`에 있으며 [Schemas/responses.py](../Schemas/responses.py)에서 관리한다. 테스트가 모든 성공 응답을 이 형식으로 검사한다.

테마·진동 등 화면 설정의 저장은 앱에서 맡는다. 가입이나 비밀번호 복구 도중 서버 재시작이 발생하면 인증번호를 재발급한다. 인증 상태를 공유하려면 외부 저장소가 필요하므로 현재 로컬 실행은 단일 워커를 사용한다.

## MySQL 테이블

- 계정과 세션에 `users`, `session`을 사용한다.
- 장치와 상태 이력에 `devices`, `state`, `state_log`를 사용한다. `devices.device_key_hash`에 장치 인증키 해시를 둔다.
- 건조기 선택과 취소 이력에 `subscribe`, `subscribe_log`를 사용한다.
- 푸시 알림 토큰에 `push_token`을 사용한다. 토큰이 기본 키이고 사용자당 최근 10개까지 보관한다.
- 알림 이력에 `notification`을 사용한다. 회원탈퇴하면 함께 지운다.
- 즐겨찾기에 `favorite`를 사용한다. `(device_id, user_id)` 복합 기본 키이다.
- `users`에는 로그인 잠금용 `failed_login_count`, `locked_until`이 있고 `number`(학번)는 유니크이다.
- 공지와 문의에 `notice`, `inquiry`를 사용한다.

신규 스키마는 [MySQL DDL](../database/schema.sql)로 설치할 수 있다. 이미 운영 중인 이전 스키마는 [001](../database/migrations/001_erd_favorite_login_lock.sql), [002](../database/migrations/002_device_key.sql), [003](../database/migrations/003_push_token.sql), [004](../database/migrations/004_notification.sql), [005](../database/migrations/005_notification_read.sql), [006](../database/migrations/006_user_gender.sql), [007](../database/migrations/007_notice_image.sql) 마이그레이션을 순서대로 적용한 뒤 `scripts/db.py check`로 확인한다. 빈 개발 스키마 초기화, 로컬 실행과 테스트 방법은 [README](../README.md)를 참조한다.
