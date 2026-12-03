# K.H.J 건조기 알림 (Flutter 앱)

기숙사 건조기 현황을 확인하고 완료 알림을 받는 앱입니다. 백엔드(`https://khj-backend.onrender.com`)와 연결되어 실제 데이터로 동작합니다. Android를 기준으로 하며 푸시(FCM)는 Android만 지원합니다.

## 연결된 기능

- 로그인 · 로그아웃 · 자동 로그인(쿠키 세션, 24시간), 세션이 끝나면 로그인 화면으로 복귀
- 회원가입(이메일 인증번호, 성별 필수), 비밀번호 찾기, 비밀번호 변경
- 성별에 맞는 세탁실만 표시: 남자 → 남자 세탁실 1·2, 여자 → 여자 세탁실. 관리자와 성별을 아직 정하지 않은 기존 계정은 모두 보이며, 성별은 가입 후 바꿀 수 없음(성별이 비어 있는 기존 계정만 프로필 설정에서 한 번 정할 수 있음)
- 건조기 현황 지도(5초 주기 갱신), 알림 신청·해제, 즐겨찾기, 고장 신고
- 공지사항, 문의하기, 프로필(이름) 수정
- 건조 종료 푸시 알림(Android), 앱 안 배너, 알림함 개별·전체 읽음 처리
- 관리자: 건조기 이용 불가 설정·해제, 건조기 상태 변경 기록, 공지 작성·삭제(삭제 전 확인), 문의 확인·상태 변경, 설정(화면 모드)

## 알아둘 점

- 서버가 무료 호스팅(Render)이라 15분 동안 요청이 없으면 잠들고, 다음 첫 요청이 20~60초 걸립니다(앱은 70초까지 기다립니다). 저장소의 `.github/workflows/keep-alive.yml`이 10분마다 서버를 깨워 둡니다. 기다리는 동안 앱은 돌아가는 건조기 로딩 화면을 보여 주고, 4초가 지나면 '서버를 깨우는 중' 안내를, 연결에 실패하면 '다시 시도' 버튼을 보여 줍니다.
- 지도의 자리와 서버 건조기(`device_id`)의 대응은 **`lib/core/layout.dart`의 `kDeviceIds` 한 곳**에서 관리합니다. 현재 서버에는 시연용 `demo-01` 한 대만 있어서 `남자 세탁실 1`의 M-1에만 연결되어 있고, 나머지 자리는 회색 "미연결"로 보입니다. 서버에 건조기가 등록되면 이 표만 고치면 됩니다.
- 앱 안 건조 완료 알림 스위치는 앱이 열린 동안의 배너와 새 푸시 알림에 적용됩니다. 서버는 `notification`과 `data`를 함께 보내며, 백그라운드와 일반 종료 상태의 시스템 알림은 Android가 표시합니다. 시스템 알림의 표시 여부와 소리·진동은 Android 알림 설정에서 관리합니다.
- 앱 내 재알림 시간 · 방해 금지 · 소리 · 진동 선택은 기기에 저장되며 실제 알림에는 아직 적용되지 않습니다.
- 백엔드에서 부족한 점은 [`docs/backend-issues.md`](docs/backend-issues.md)에 정리했습니다.

## 실행

```powershell
flutter pub get
flutter run
```

로컬 백엔드로 시험하기(운영 서버·DB를 건드리지 않음). 백엔드를 PC의 `127.0.0.1:8000`에 띄운 뒤 에뮬레이터에서:

```powershell
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

`10.0.2.2`는 에뮬레이터에서 본 PC 주소입니다. 디버그 빌드에서만 `http`를 허용합니다(`android/app/src/debug/AndroidManifest.xml`).

릴리스 APK 만들기:

```powershell
flutter build apk --release
# build/app/outputs/flutter-apk/app-release.apk
```

푸시를 쓰려면 `android/app/google-services.json`(Firebase 프로젝트 `khj-dryer`)이 있어야 합니다. 파일이 없어도 앱은 푸시 없이 정상 동작합니다. Android 13 이상에서는 알림 권한을 허용해야 하며, 알림을 탭하면 건조기 상태와 알림함을 갱신합니다. Android 빌드에는 SDK 플랫폼 37.0이 필요합니다.

## 검증

```powershell
dart analyze lib test
flutter test
```

참고: 경로에 한글·괄호가 있으면 `flutter analyze`의 분석 서버가 비정상 종료하므로 `dart analyze`를 사용합니다.

## 구조

- `lib/core/` — API 클라이언트(`api_client.dart`), 서버 기능(`repository.dart`, `auth_repository.dart`, `admin_repository.dart`), 앱 상태(`live_app_state.dart`, `session.dart`), 푸시(`push_service.dart`), 지도 대응표(`layout.dart`)
- `lib/screens/` — 화면
- `test/` — 단위 테스트(`test/core`)와 위젯 테스트(`test/widget_test.dart`, 가짜 서버로 동작)
- `docs/superpowers/` — 설계 · 구현 계획 · 진행 기록
