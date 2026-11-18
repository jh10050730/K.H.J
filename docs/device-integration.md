# ESP32·앱 연동 계약

2026-11-18 변경 기준입니다. ESP32가 건조 상태, 완료·중단 여부, 건조 시간과 진행률을 계산합니다. 서버는 보고받은 상태를 저장하고 구독자에게 상태 변경 알림을 생성합니다.

## 상태 전송

등록된 장치에 `PATCH /api/v1/state/{device_id}`를 호출합니다. 기존 `POST /api/v1/devices/{device_id}/events`도 같은 상태 저장 로직을 사용하는 호환 경로로 제공합니다. 두 경로 모두 인증 없이 호출합니다. 장치 등록은 README의 `add-device` 명령을 사용하며 등록되지 않은 장치는 `404`를 반환합니다.

```http
PATCH /api/v1/state/dryer-01
Content-Type: application/json
```

```json
{
  "state": "used",
  "elapsed_seconds": 75,
  "remaining_seconds": 900,
  "progress": 0.375
}
```

필수 필드는 `state` 하나입니다. 허용값은 `used`, `not_used`, `paused`, `error`, `completed`, `stopped`, `unavailable`입니다. 서버는 전류·진동값이나 경과 시간을 이용해 상태를 다시 판정하지 않습니다. 장치가 보낸 `completed`와 `stopped`를 그대로 반영합니다. `not_used`는 대기 상태로 저장합니다.

`elapsed_seconds`, `remaining_seconds`는 0 이상의 정수이며 최대 2,147,483,647입니다. `progress`는 0~1 사이의 유한한 숫자입니다. 이 값들은 선택 사항이며 요청에서 생략하면 DB와 조회 응답에 `null`로 반영합니다. 서버가 시간을 계산하거나 진행률을 보정하지 않습니다.

`measured_at`은 선택 사항인 UTC ISO 8601 측정 시각입니다. 생략하면 서버 수신 시각을 사용합니다. 현재 저장된 측정 시각보다 오래된 상태는 적용하지 않습니다. 현재보다 5분 넘게 미래인 측정은 `422`를 반환합니다.

기존 펌웨어의 `Vibration`, `Current`, 가속도 배열 `V_Data_before`, `V_Data_After`, 전류 `C_Data`, 진동수 `vibration_hz`도 선택 필드로 받습니다. 가속도 배열은 함께 보내며 각각 유한한 숫자 세 개입니다. 전류는 0 이상의 유한한 숫자나 숫자 문자열입니다. 기존 `V_data_before`, `V_data_after`, `C_data` 철자도 호환됩니다. 해당 측정 원본을 별도로 보관하지 않습니다.

센서 오류는 `state: "error"`와 선택 필드 `sensor_error`로 보고합니다. 정상 상태를 보낼 때 오류 설명을 생략하면 기존 오류 설명은 해제됩니다.

이벤트 ID 저장·해시·중복 이벤트 충돌 검사를 제거했습니다. 기존 펌웨어가 보내는 `event_id`는 무시합니다. `POST /events`의 `applied`는 측정 시각 검사를 통과해 상태를 반영했으면 `true`, 오래된 측정이라 무시했으면 `false`입니다. 같은 상태를 반복 전송해도 상태 변경 로그와 알림은 추가하지 않습니다. 서버는 DB 트랜잭션과 장치별 잠금으로 동시 요청의 상태 변경을 직렬화합니다.

## 구독과 알림

사용 중인 장치에 여러 사용자가 구독할 수 있습니다. `completed`, `stopped`, `paused`로 상태가 바뀌면 해당 종류의 알림 설정을 확인해 구독자별 알림을 생성합니다. `completed`, `stopped`, `not_used`로 바뀌면 현재 구독을 해제하고 `subscribe_log`에 기록합니다. `not_used` 전환에서는 완료·중단을 추정하지 않습니다.

서버 알림 설정은 `notifications_enabled`, `completed`, `paused`, `stopped`입니다. 테마와 앱 진동 설정은 앱에서 저장합니다. `/api/v1/notifications/stream`은 로그인 쿠키를 사용하는 SSE입니다. 휴대폰 푸시는 FCM 설정과 앱의 푸시 토큰 등록이 필요합니다.

## 조회와 제거된 API

앱은 `/api/v1/devices`에서 장치가 보고한 상태, 시간, 진행률, 오류 설명, 구독자 수를 조회합니다. `available`은 상태가 `not_used`, `completed`, `stopped`인 경우 `true`입니다. 서버의 건조 시간 추정과 통신 지연 판정을 제거했습니다. 관리자 상태 변경 이력은 `/api/v1/admin/devices/{device_id}/history`의 `state_changes`로 조회합니다.

건조 회차별 사용자 이력 경로 `/api/v1/users/me/history`, `/api/v1/users/me/history/{cycle_id}`와 관리자 이용 불가 설정 경로 `/api/v1/admin/devices/{device_id}/availability`를 제거했습니다. 상세 요청 스키마는 `/docs` 또는 `docs/openapi.json`을 확인합니다.
