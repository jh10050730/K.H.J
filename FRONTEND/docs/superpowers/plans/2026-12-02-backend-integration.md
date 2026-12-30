> 2026-12-30 현재 기준: 운영 기본 주소는 Render `https://khj-backend.onrender.com`이며 남자 세탁실 26자리 ID가 매핑돼 있습니다(실제 등록/설치와 구별). 여자 세탁실·센서 보정·실기기 인수는 이번 범위에서 제외합니다. 미지원 재알림/방해 금지/소리/진동 조작은 제거하고 안내로 대체했습니다. Android 서명 APK/GitHub 릴리스, 구독 1명, 푸시 탭 갱신 동작을 유지합니다. 아래 과거 기록의 옛 서버·demo-01 한 대·없는 API·Git 미사용 설명은 당시 이력이며 현재 명세가 아닙니다. 최신 범위는 FRONTEND/README.md와 docs/backend-issues.md를 따릅니다.

# K.H.J 앱 백엔드 연동 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** mock 데이터로 도는 K.H.J Flutter 앱을 `https://khj-backend.onrender.com`과 실제로 통신하게 만들고 release APK를 만든다.

**Architecture:** `lib/core/`에 API 클라이언트·모델·대응표를 두고, 기존 `MockAppState`를 같은 getter 모양의 `LiveAppState`로 교체해 화면 수정을 최소화한다. 인증은 쿠키 세션, 상태는 5초 조회, 알림은 FCM(Android).

**Tech Stack:** Flutter 3.47 / Dart 3.13, `dio`, `dio_cookie_manager`, `cookie_jar`, `path_provider`, `shared_preferences`, `firebase_core`, `firebase_messaging`, `flutter_local_notifications`.

**Spec:** `docs/superpowers/specs/2026-12-02-backend-integration-design.md`

> 프로젝트는 git 저장소가 아니므로 커밋 단계는 없다. 각 Task 끝에 `flutter analyze`와 `flutter test`가 통과해야 한다.

## Global Constraints

- 서버 주소 `https://khj-backend.onrender.com`, 요청 제한 시간 70초(connect/receive/send 모두).
- 시각은 UTC `Z` 문자열 → 화면에는 `toUtc().add(Duration(hours: 9))`로 한국 시간 표시.
- 로그인 필드는 이메일. `number`는 `^[0-9]{4}$`, 비밀번호 8~128자.
- 인증번호 확인 응답 키는 `massage`. 6자리 숫자 코드.
- 상태 조회 간격은 `GET /api/v1/info`의 `poll_interval_seconds`(실패 시 5초).
- 가짜 상태를 진짜처럼 표시하지 않는다: 서버/대응표에 없는 자리는 "미연결"(회색).
- `google-services.json`이 없어도 빌드·실행되어야 한다(푸시만 꺼짐).
- 한국어 UI 문구 유지. 기존 위젯 키(`Key('loginId')` 등)는 가능하면 유지.

## Review Focus

- 잘못된 비밀번호(401) · 10회 실패 잠금(429, 서버 메시지의 분 단위 안내) → 화면에 서버 `detail`을 그대로 표시.
- 서버 콜드 스타트(첫 요청 20~60초) → 로딩 표시를 유지하고 70초 안에 끊지 않는다. 그 뒤에도 실패하면 "다시 시도" 안내.
- 세션 만료(401)가 화면 사용 중에 발생 → 로그인 화면으로 이동, 입력 중이던 화면이 크래시하지 않는다.
- 구독 409(사용 중 아님 / 다른 사용자가 이미 선택) → 서버 메시지를 스낵바로 보여 주고 알림 상태는 바꾸지 않는다.
- `communication_error` 장치와 서버에 없는 `device_id` → 사용 가능으로 보이면 안 됨(통신 오류 표시 / 미연결).
- 구독한 건조기가 `completed/stopped/not_used`로 바뀌면 로컬 구독 표시를 해제.
- 네트워크 없음(비행기 모드) → 앱이 죽지 않고 통신 실패 안내.

---

### Task 1: 의존성·권한·API 클라이언트

**Files:**
- Modify: `pubspec.yaml`, `android/app/src/main/AndroidManifest.xml` (INTERNET, POST_NOTIFICATIONS 권한)
- Create: `lib/core/api_client.dart`, `lib/core/models.dart`, `lib/core/time.dart`
- Test: `test/core/api_client_test.dart`, `test/core/models_test.dart`

**Interfaces:**
- Produces:
  - `class ApiException implements Exception { final int? status; final String message; bool get unauthorized; bool get network; }`
  - `class ApiClient { ApiClient({Dio? dio, CookieJar? jar, String baseUrl = kBaseUrl}); Future<T> get<T>(String path, {Map<String,dynamic>? query}); Future<T> post<T>(String path, {Object? body}); Future<T> patch<T>(...); Future<T> delete<T>(String path, {Object? body}); final StreamController<void> unauthorizedEvents; }` — 실패 시 `ApiException`(서버 `detail`이 문자열이면 그대로, 422의 리스트면 첫 `msg`).
  - `models.dart`: `DeviceStatus`, `UserProfile`, `Notice`, `Inquiry`(+`reporter`), `StateChange` — 각각 `factory X.fromJson(Map<String,dynamic>)`; 시각 필드는 `DateTime?`(UTC).
  - `String kstLabel(DateTime utc)` → `'26.12.02 00:16'`, `String agoLabel(DateTime utc, DateTime now)` → `'28분 전'`.

- [ ] **Step 1: 테스트 작성** — fake `HttpClientAdapter`로 (a) 401 응답 → `ApiException.unauthorized == true`이고 `unauthorizedEvents`에 이벤트 1회, (b) `{"detail":"장치가 존재하지 않습니다."}` 404 → `message` 동일, (c) 422 detail 리스트 → 첫 `msg`, (d) 연결 실패 → `network == true`, (e) 기본 타임아웃이 `Duration(seconds: 70)`. 모델 테스트: `/devices` 실제 응답 JSON(`demo-01`)을 파싱해 `state=='used'`, `available==false`, `lastSeenAt.isUtc`; `kstLabel(DateTime.utc(2026,12,1,15,16))=='26.12.02 00:16'`.
- [ ] **Step 2: 실행해 실패 확인** — `flutter test test/core` → FAIL(파일 없음).
- [ ] **Step 3: 구현** — 위 시그니처대로. `kBaseUrl` 상수, 쿠키는 `PersistCookieJar(storage: FileStorage(<앱 문서 폴더>/cookies))`를 `main()`에서 만들어 주입하고 테스트는 `CookieJar()`. 매니페스트에 `INTERNET`, `POST_NOTIFICATIONS` 추가.
- [ ] **Step 4: 통과 확인** — `flutter test test/core && flutter analyze` → PASS.

### Task 2: 지도 대응표

**Files:** Create `lib/core/layout.dart`; Modify `lib/mock_app_state.dart`의 `DryerRef`를 `lib/core/layout.dart`로 이동(재-export). Test `test/core/layout_test.dart`.

**Interfaces:**
- Produces: `const Map<String,String> kDeviceIds = {'0:1': 'demo-01'};` (키 `'$room:$number'`, room은 세탁실 탭 인덱스 0/1/2), `String? deviceIdFor(DryerRef)`, `DryerRef? dryerFor(String deviceId)`.
- 파일 맨 위 주석: "층별 건조기 대수와 device_id는 백엔드 등록 후 여기만 고친다."

- [ ] **Step 1: 테스트** — `deviceIdFor(DryerRef(0,1))=='demo-01'`, `deviceIdFor(DryerRef(0,2))==null`, `dryerFor('demo-01')==DryerRef(0,1)`, `dryerFor('zzz')==null`.
- [ ] **Step 2~4:** 실패 확인 → 구현 → 통과.

### Task 3: LiveAppState (상태·조회·구독·즐겨찾기·설정 저장)

**Files:** Create `lib/core/live_app_state.dart`, `lib/core/repository.dart`; Modify `lib/mock_app_state.dart`(삭제하고 `LiveAppState`로 대체, `KhjNotification*`·`DryerRef` 유지), 사용처 import. Test `test/core/live_app_state_test.dart`.

**Interfaces:**
- Consumes: Task 1 `ApiClient`/모델, Task 2 대응표.
- Produces: `abstract class Repository { Future<List<DeviceStatus>> devices(); Future<List<DeviceStatus>> favorites(); Future<void> subscribe(String id); Future<void> unsubscribe(String id); Future<void> addFavorite(String id); Future<void> removeFavorite(String id); Future<int> pollSeconds(); }` + `ApiRepository(ApiClient)`.
- `class LiveAppState extends ChangeNotifier` — `LiveAppState(Repository repo, SharedPreferences prefs)`; 기존 getter 유지: `alerts`, `favorites`, `finished`, `inbox`, `banner`, 설정 필드/세터(`completeNotifications, notificationSound, vibration, quietHours, reminderMinutes`), `profileName/profileEmail`. 추가: `DeviceStatus? statusOf(DryerRef)`, `MachineView viewOf(DryerRef)`(enum `available/using/unavailable/unlinked/commError`), `Future<String?> toggleAlert(DryerRef)`(오류 메시지 반환), `Future<void> toggleFavorite(DryerRef)`, `void startPolling()/stopPolling()`, `bool loading`, `String? loadError`.
- `viewOf` 규칙: 대응표에 없거나 서버에 없음→`unlinked`; `communicationError`→`commError`; `unavailable`/`error`→`unavailable`; `available`→`available`; `used/paused`→`using`; 그 외 `available`이 false면 `unavailable`.

- [ ] **Step 1: 테스트(fake Repository)** — (a) `demo-01`이 `used`면 `viewOf(DryerRef(0,1))==using`, 대응표 밖 `DryerRef(0,2)==unlinked`; (b) `communication_error:true` → `commError`; (c) `toggleAlert`가 409 예외를 받으면 서버 메시지를 반환하고 `alerts`는 그대로; (d) 구독 후 폴링 결과가 `completed`로 바뀌면 `alerts`에서 제거되고 `finished`에 추가; (e) 설정 세터가 `SharedPreferences`에 저장되고 새 인스턴스에서 복원; (f) 폴링 실패 시 `loadError` 설정, 다음 성공 시 해제.
- [ ] **Step 2: 실패 확인** — `flutter test test/core/live_app_state_test.dart`.
- [ ] **Step 3: 구현** — `Timer.periodic`(간격은 `pollSeconds()`), 구독한 `device_id` 집합은 prefs(`subscribedIds`)에 저장·복원. 즐겨찾기는 `favorites()` 결과를 `dryerFor`로 변환(서버에 있으나 대응표에 없는 것은 목록에서 제외).
- [ ] **Step 4: 통과 확인** — `flutter test && flutter analyze`.

### Task 4: 세션·로그인·로그아웃

**Files:** Create `lib/core/session.dart`; Modify `lib/main.dart`, `lib/screens/auth_screens.dart`(LoginScreen `_login`), `lib/screens/main_shell.dart`(서랍의 `'황지후님'`→프로필 이름, 로그아웃). Test `test/core/session_test.dart`, `test/widget_test.dart` 갱신.

**Interfaces:**
- Produces: `class Session extends ChangeNotifier { Future<void> restore(); Future<String?> login(String email, String password); Future<void> logout(); UserProfile? get user; bool get isAdmin; bool get restoring; }` — `login`은 실패 시 서버 메시지 문자열, 성공 시 null(이후 `GET /users/me`로 프로필 로드). `logout`은 푸시 토큰 해제 훅 `Future<void> Function()? beforeLogout` 호출 후 `POST /logout`, 쿠키 삭제, 로컬 구독 목록 초기화.
- 앱 시작 시 `restore()`로 쿠키가 유효하면 로그인 화면을 건너뜀(`isAdmin`에 따라 `AdminShell`/`MainShell`). `unauthorizedEvents` 수신 시 로그인 화면으로.
- 로그인 화면: "아이디" 라벨을 "이메일"로, 키보드 `emailAddress`, 전송 중 버튼 비활성+진행 표시, 실패 시 서버 메시지를 필드 아래/스낵바에 표시. 기존 `admin` 하드코딩 분기와 `JHY_MOCK_ROLE` 우회는 테스트 전용 주입(`Session.fake`)으로만 남긴다.

- [ ] **Step 1: 테스트** — fake `ApiClient`: 성공 로그인 `is_admin:true`→`isAdmin`; 401 → 반환 문자열이 서버 detail; 429 → 잠금 메시지 그대로; `restore()`가 401이면 `user==null`; `logout()`이 `beforeLogout` 후 `/logout` 호출. 위젯 테스트: 잘못된 입력 시 검증 메시지, 로그인 중 버튼 비활성.
- [ ] **Step 2~4:** 실패 확인 → 구현 → `flutter test && flutter analyze`.
- [ ] **Step 5: 실제 서버 확인** — 에뮬레이터에서 잘못된 비밀번호로 로그인 → 서버 메시지가 보이는지 스크린샷으로 확인(콜드 스타트 지연 포함).

### Task 5: 가입 · 비밀번호 찾기 · 비밀번호 변경

**Files:** Modify `lib/screens/auth_screens.dart`(SignupScreen, ForgotPasswordScreen, PasswordChangeScreen); Create `lib/core/auth_api.dart`. Test `test/core/auth_api_test.dart`.

**Interfaces:**
- Produces: `class AuthApi { AuthApi(ApiClient); Future<void> sendSignupCode(String email); Future<void> verifySignupCode(String email, String code); Future<void> signup({required String email, required String name, required String number, required String password}); Future<void> forgotPassword({required String email, required String name, required String number}); Future<void> verifyForgotCode(String email, String code); Future<void> changePasswordAuth(String current); Future<void> changePassword(String next); }` — 실패는 `ApiException`.
- 가입 4단계: 학년·반·번호 선택 → `number = grade + class + 번호 2자리 0패딩`(4자리). 마지막 단계 "인증 하기"→`sendSignupCode`, 코드 입력→`verifySignupCode` 후 `signup`. 비밀번호 찾기 1단계 `forgotPassword`(계정 없음 응답이면 기존 `_AccountNotFoundSheet`), 2단계 `verifyForgotCode`, 이어서 `changePassword`. 비밀번호 변경(로그인 상태)은 `changePasswordAuth(현재)` → `changePassword(새)`.
- 서버 확인 필요: `/forget/check/email_code` 성공 후 `/change/password`가 쿠키 세션으로 동작하는지, `/change/password_auth`의 의미 — 테스트 계정으로 실제 호출해 확인하고 어긋나면 사용자에게 보고.

- [ ] **Step 1: 테스트** — 번호 조합 `('2','4','16')→'2416'`, `('1','3','5')→'1305'`; `massage` 키 응답 파싱; `verifySignupCode`가 `success:false`이면 `ApiException`.
- [ ] **Step 2~4:** 실패 → 구현 → 통과.
- [ ] **Step 5: 실제 서버 확인** — 사용자의 테스트 이메일로 가입(인증번호는 사용자가 알려 줌), 가입 직후 로그인 성공까지 확인.

### Task 6: 홈 화면(지도·상세·알림 신청·즐겨찾기·고장 신고)

**Files:** Modify `lib/screens/home_screen.dart`, `lib/screens/main_shell.dart`. Test `test/home_screen_test.dart`.

**Interfaces:** Consumes Task 3 `LiveAppState.viewOf/toggleAlert/toggleFavorite`, Task 1 `ApiClient`(고장 신고 `POST /api/v1/inquiries {device_id, error_type:'고장', title, content}`).

- [ ] **Step 1: 테스트(fake LiveAppState)** — `demo-01` 자리(0,1)는 cyan(사용 중), 대응표 밖 자리는 회색 비활성이며 탭해도 상세가 열리지 않거나 "미연결" 안내; `commError` 자리는 통신 오류 문구; 알림 신청 409 시 서버 메시지 스낵바.
- [ ] **Step 2: 실패 확인.**
- [ ] **Step 3: 구현** — `_rawCells`의 하드코딩 상태(`using/available/unavailable`)를 제거하고 `state`는 `viewOf`로 결정(자리·번호 배치는 유지). 상세 시트의 "사용 중"일 때만 알림 신청 버튼 활성(서버 규칙). 상단에 `loadError` 시 "서버와 통신에 실패했어요 · 다시 시도" 배너. 고장 신고는 `POST /inquiries`.
- [ ] **Step 4: 통과 확인** — `flutter test && flutter analyze`.
- [ ] **Step 5: 실제 서버 확인** — 로그인 후 `demo-01` 자리가 "사용 중"으로 보이고, 알림 신청/해제가 서버에 반영(`GET /devices`의 `subscriber_count` 1→0)되는지 확인. 나머지 자리는 회색.

### Task 7: 마이페이지·설정·문의·프로필 수정·공지/알림 탭

**Files:** Modify `lib/screens/my_screens.dart`, `lib/screens/notice_screen.dart`. Test `test/my_notice_test.dart`.

**Interfaces:** Consumes `Session.user`, `LiveAppState`. Produces `ProfileRepo`(또는 `Session.updateProfile({String? name, String? number})` → `PATCH /users/me`), `Future<List<Notice>> notices()`, 문의 `POST /inquiries`, 내 문의 `GET /inquiries`.

- [ ] **Step 1: 테스트** — 프로필 카드에 `user.name`/`email` 표시(하드코딩 `황지후`·`20261416@dsm.hs.kr` 제거), 수정 시 `PATCH` 본문이 `{name, number}`, 409(이미 등록된 학번) 메시지 표시; 공지 목록이 서버 순서(고정글 먼저)이며 `황지후님 … 조회 13` 대신 `26.12.02` 날짜만 표시; 알림 탭이 `inbox`(로컬)를 표시.
- [ ] **Step 2~4:** 실패 → 구현 → 통과. 문의 화면 전송은 `POST /inquiries`(`error_type`, 선택 `device_id`, `title`, `content`), 성공 시 기존 완료 화면.
- [ ] **Step 5: 실제 서버 확인** — 프로필 수정·문의 등록이 서버에 남는지(`GET /inquiries`) 확인.

### Task 8: 관리자 기능

**Files:** Modify `lib/screens/admin_screens.dart`, `lib/screens/home_screen.dart`(`_AdminMachineDetail`). Test `test/admin_test.dart`.

**Interfaces:** Produces `AdminRepository`: `devices()`(`GET /admin/devices`), `setAvailability(String id, bool unavailable, {String? reason})`(`PATCH …/availability`, 409=이미 같은 상태), `history(String id)`(`state_changes`), `notices()/createNotice({title,content,pinned})/deleteNotice(id)`, `inquiries({status})/inquiry(id)/setInquiryStatus(id, 'unread'|'reviewing'|'resolved')`.

- [ ] **Step 1: 테스트** — 이용 불가 설정 시 `PATCH {unavailable:true, reason}`, 409 메시지 표시; 로그 화면이 `state_changes`를 `상태 · 한국시간 · 사유`로 표시(사용자 이름 열 제거); 공지 작성 본문 `{title, content, pinned:false}`; 문의 상세가 `reporter.name/number` 표시, 상태 변경 호출.
- [ ] **Step 2~4:** 실패 → 구현(관리자 상세의 `OOO님`·`28분`·`2명` 하드코딩은 `last_updated_at` 경과 시간과 `subscriber_count`로 대체, 사용자 이름 줄은 삭제) → 통과.
- [ ] **Step 5: 실제 서버 확인** — **관리자 계정이 있을 때만.** 없으면 이 단계는 "미검증"으로 보고서에 적는다.

### Task 9: FCM 푸시 (Android)

**Files:** Create `lib/core/push.dart`; Modify `pubspec.yaml`(이미 Task 1에서 추가), `android/settings.gradle.kts`·`android/app/build.gradle.kts`(google-services 플러그인은 `android/app/google-services.json`이 있을 때만 적용), `lib/main.dart`, `lib/core/session.dart`. Test `test/core/push_test.dart`.

**Interfaces:**
- Produces: `class PushService { PushService(ApiClient, {required void Function(KhjNotification) onMessage}); Future<void> init(); Future<void> registerToken(); Future<void> unregisterToken(); bool get available; }`
- `init()`: `google-services.json`/초기화 실패 시 `available=false`로 조용히 종료. 가능하면 `Firebase.initializeApp()`, 알림 권한 요청(Android 13+), 포그라운드 메시지는 `flutter_local_notifications`로 표시하고 `onMessage`로 `inbox`에 저장, 알림 탭 시 `data.device_id` 건조기 상세로 이동.
- `registerToken()`은 로그인 직후 `POST /push-tokens {token, platform:'android'}`, `onTokenRefresh`도 동일. `Session.beforeLogout = push.unregisterToken`(`DELETE /push-tokens {token}`).

- [ ] **Step 1: 테스트** — fake `ApiClient`: `registerToken`이 `{'token': 't', 'platform': 'android'}`로 POST; `unregisterToken`이 DELETE 본문에 같은 토큰; 초기화 실패 시 `available==false`이며 `registerToken`은 아무것도 호출하지 않음; 푸시 `data`(`type:run_end, device_id, state`) → `KhjNotification` 변환(`completed`→"건조가 끝났어요", `stopped`→"작동이 멈췄어요").
- [ ] **Step 2~4:** 실패 → 구현 → 통과.
- [ ] **Step 5: 실제 확인** — `google-services.json`이 있으면 실제 기기/에뮬레이터에서 토큰 등록 응답 200과 `flutter run` 로그 확인. 없으면 "푸시 미검증(Firebase 파일 대기)"로 보고.

### Task 10: 정리·검증·APK

**Files:** Modify `README.md`(실행·서버 연결·푸시 설정 방법 갱신), `android/app/build.gradle.kts`(release 서명은 debug 키 유지), Create `docs/backend-issues.md`.

- [ ] **Step 1:** `grep -rn "황지후\|20261416\|OOO\|JHY_MOCK_ROLE\|KHJ_DEMO" lib` — 남은 하드코딩 가짜 데이터가 없어야 함(테스트 주입용 제외).
- [ ] **Step 2:** `flutter analyze && flutter test` → 모두 통과.
- [ ] **Step 3:** `flutter build apk --release` → `build/app/outputs/flutter-apk/app-release.apk` 생성, 파일 크기 확인.
- [ ] **Step 4:** 에뮬레이터에 release APK 설치(`adb install -r`) → 실제 서버로 로그인(테스트 계정) → 홈 지도 → `demo-01` 상세 → 알림 신청/해제 → 공지 → 마이페이지 → 로그아웃까지 스크린샷으로 확인하고 직접 본다.
- [ ] **Step 5:** `docs/backend-issues.md`에 서버 측 요청 정리: 구독 목록 API 없음, 알림함 API 없음, 건조기 위치(세탁실·층·번호) 필드 없음, 공지 작성자·조회수 없음, 관리자 로그에 사용자 없음, 건조기당 구독 1명 제한(여럿이 기다릴 때 문제) 확인 요청.
- [ ] **Step 6:** 최종 보고: APK 경로, 검증한 것/못 한 것(관리자·푸시 등)을 구분해 적는다.
