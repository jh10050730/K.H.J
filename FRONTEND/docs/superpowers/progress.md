> 2026-12-30 현재 기준: 운영 기본 주소는 Render `https://khj-backend.onrender.com`이며 남자 세탁실 26자리 ID가 매핑돼 있습니다(실제 등록/설치와 구별). 여자 세탁실·센서 보정·실기기 인수는 이번 범위에서 제외합니다. 미지원 재알림/방해 금지/소리/진동 조작은 제거하고 안내로 대체했습니다. Android 서명 APK/GitHub 릴리스, 구독 1명, 푸시 탭 갱신 동작을 유지합니다. 아래 과거 기록의 옛 서버·demo-01 한 대·없는 API·Git 미사용 설명은 당시 이력이며 현재 명세가 아닙니다. 최신 범위는 FRONTEND/README.md와 docs/backend-issues.md를 따릅니다.

# SDD ledger — plan: docs/superpowers/plans/2026-12-02-backend-integration.md
Pre-flight: Task 3 consumes Task1 ApiClient/models + Task2 layout; Task4 Session consumes Task1; Task9 PushService consumes Task1+Task4 hooks. No conflicts found.
Ruling: no git repo, so no worktree/commits/task-start scripts; progress tracked in this file — user project is not under git; cost if wrong: none (no history to roll back).
Ruling: Firebase via console-registered Android app + google-services.json (not flutterfire configure/firebase_options.dart) — firebase CLI login needs the user's Google account; Firebase.initializeApp() reads google-services.json natively; Android-only guarded by Platform.isAndroid per backend team.
Ruling: use `dart analyze lib test` instead of `flutter analyze` — flutter analyze crashes (LSP JSON framing) on the non-ASCII project path; cost if wrong: none, same analyzer.
Task 1: complete (tests: flutter test → all green incl. 13 new core tests; google-services.json placed in android/app, Android app K.H.J registered in Firebase khj-dryer)
Task 2: complete (tests: flutter test → 29/29 green)
Task 3: complete (tests: flutter test test/core → 33/33 green; screens not yet rewired — done in Tasks 4/6/7)
Task 4: complete (login/session/MainShell/home wired to live state; flutter test all green)
Task 5: complete (signup/forgot/change password wired to AuthRepository; widget tests green; real-server email flows unverified — need email code from user)
Task 6: complete (home map/detail server-driven; real-server check pending in Task 10)
Task 7: complete (notices/inquiry/profile wired; flutter test 82 passed)
Task 8: complete (admin repo + screens server-driven; flutter test 93 passed; admin real-server unverified — no admin account)
Task 9: code complete (PushService + handlePush w/ dedupe, tests green); device push verification pending
Task 10: APK built (69MB), installed on emulator-5554, real-server wrong-login verified; final review: self-review (no subagent used)

## 2026-12-02 코드 리뷰 후속 수정

- 서버 로그아웃 실패 시에도 로컬 세션 쿠키를 삭제한다. 세션 종료 시 푸시 리스너를 해제하고 이전 요청의 사용자 상태 반영을 막는다.
- 앱 안 완료 알림 스위치를 폴링과 포그라운드 푸시에 적용했다. 백그라운드 알림 및 미지원 설정의 범위를 설정 화면에 표시했다.
- Claude 최종 검토에서 확인한 두 경로를 수정했다. 복원 중 401이면 이전 계정 데이터를 지우고, 문의·프로필 화면에서 탭을 바꿀 때 로그인 상태를 관리하는 첫 화면을 보존한다.
- `dart analyze lib test` 오류·경고 0건, 정보 진단 6건. `flutter test --no-pub` 메인 앱 105개, 프로토타입 1개 통과. `flutter build apk --release --no-pub` 성공.
- FCM 실제 기기 수신, 서버의 notification 블록 및 완료 회차 ID는 확인이 필요하다. 오프라인 로그아웃이나 세션 만료 때는 서버의 토큰 삭제를 보장할 수 없다.
