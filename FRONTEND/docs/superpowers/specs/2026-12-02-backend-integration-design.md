> 2026-12-30 현재 기준: 운영 기본 주소는 Render `https://khj-backend.onrender.com`이며 남자 세탁실 26자리 ID가 매핑돼 있습니다(실제 등록/설치와 구별). 여자 세탁실·센서 보정·실기기 인수는 이번 범위에서 제외합니다. 미지원 재알림/방해 금지/소리/진동 조작은 제거하고 안내로 대체했습니다. Android 서명 APK/GitHub 릴리스, 구독 1명, 푸시 탭 갱신 동작을 유지합니다. 아래 과거 기록의 옛 서버·demo-01 한 대·없는 API·Git 미사용 설명은 당시 이력이며 현재 명세가 아닙니다. 최신 범위는 FRONTEND/README.md와 docs/backend-issues.md를 따릅니다.

# K.H.J 앱 ↔ 백엔드 연동 설계

작성일 2026-12-02 · 백엔드: https://khj-backend.onrender.com (명세 `/docs`, 소스 github.com/jh10050730/K.H.J `BACKEND/`)

## 목적
mock 데이터로만 도는 `jhy_flutter_app`을 실제 서버와 통신하는 앱으로 만들고, 설치 가능한 release APK를 만든다.
사용자(본인)가 "실제로 작동하는 앱"을 원함. 대상은 Android(iOS 알림은 APNs 키가 없어 제외).

## 목표 / 비목표
- 목표: 로그인·가입·비밀번호 찾기/변경, 건조기 현황(5초 조회), 알림 신청(구독), 즐겨찾기, 공지, 문의(고장 신고), 관리자 기능, FCM 푸시(Android), release APK.
- 비목표: iOS 푸시, 서버 수정, 새 화면 디자인. 안티골: 서버에 없는 값을 가짜로 채워 진짜처럼 보이게 하는 것.

## 제약 (사용자·백엔드 팀이 확정한 것)
- 인증: `POST /api/v1/users/login`(이메일+비밀번호) → `session_id` 쿠키, 24시간, 401이면 재로그인. 쿠키는 디스크에 저장.
- 요청 제한 시간 60초 이상(무료 서버 콜드 스타트 20~60초) → 70초로 한다.
- 모든 시각은 UTC `…Z`. 화면에는 한국 시간(UTC+9)으로 표시.
- 인증번호 확인 API 두 개(`/check/email_code`, `/forget/check/email_code`)의 응답 키는 `massage`(오타 그대로).
- 상태 조회 간격은 `GET /api/v1/info`의 `poll_interval_seconds`(현재 5).
- FCM 프로젝트 `khj-dryer`: 로그인 직후 `POST /api/v1/push-tokens {token, platform}`, 로그아웃 직전 `DELETE /api/v1/push-tokens`. `google-services.json`이 있어야 하며 아직 없음 → 없을 때도 빌드·실행이 되어야 한다.
- `demo-01`은 항상 "사용 중·온라인"인 시연용 가짜 장치.
- 건조기 대수(층별)는 미확정 → 앱 안의 대응표 한 파일에서만 고친다.

## 접근 (사용자가 A로 진행하기로 함)
지도 UI는 유지. `lib/core/layout.dart`의 대응표가 지도 자리 `(세탁실 탭, 번호)` → `device_id`를 지정. 서버에 없거나 대응표에 없는 자리는 회색 "미연결". 기존 `MockAppState`는 getter 모양을 유지한 채 `LiveAppState`로 바꿔 화면 수정을 최소화한다.
검토했지만 채택 안 한 것: 목록 UI로 교체(디자인 변경), 예시 상태 유지(실제와 구분 불가).

## 백엔드에서 읽은 규칙 (소스 기준)
- 구독은 `used` 상태일 때만(아니면 409), **한 건조기당 1명**(다른 사람이 이미 선택하면 409), 가동이 끝나면 서버가 구독을 자동 해제하고 푸시를 보냄.
- 내 구독 목록 API가 없음 → 앱이 구독한 `device_id`를 기기에 저장하고, 장치 상태가 `completed/stopped/not_used`가 되면 해제된 것으로 본다.
- 알림함 API가 없음 → 받은 FCM 메시지를 기기에 저장해 "알림" 탭에 보여 준다.
- 공지에는 작성자·조회수가 없음 → 날짜만 표시. 관리자 로그는 사용자 이름이 없음 → 상태 변경 이력(상태·시각·사유)만 표시.
- 로그인 ID는 이메일. 학번 `number`는 4자리 숫자(학년 1 + 반 1 + 번호 2). 비밀번호 8자 이상.
- `state`: used · not_used · paused · completed · stopped · error · unavailable(점검) · unknown. `communication_error`면 통신 오류.

## 설정 화면
소리·진동·조용한 시간·재알림은 서버에 없는 기능 → 기기에만 저장하고 서버 푸시에는 영향 없음(화면에 그대로 둔다).

## 빌더에게 맡기는 것
위젯 내부 레이아웃 조정, 오류 문구 세부 표현, 로딩 표시 방식.
