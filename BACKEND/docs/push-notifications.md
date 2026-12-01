# 푸시 알림 (FCM) 앱 연동 안내

건조기를 **선택(알림 구독, `POST /api/v1/subscribe/add`)** 한 사용자는 가동이 끝나면 앱이 꺼져 있어도 알림을 받습니다.

| 서버 판정 | 제목 | 내용 예 |
| --- | --- | --- |
| `completed` (40분 이상 가동 후 멈춤) | 건조 완료 | 1번 건조기 건조가 끝났습니다. 빨래를 꺼내 주세요. |
| `stopped` (40분 미만에 멈춤) | 작동 중단 | 1번 건조기이(가) 작동을 멈췄습니다. |

알림의 `data`에는 `{"type": "run_end", "device_id": "dryer-01", "state": "completed"}`가 들어 있어, 알림을 눌렀을 때 해당 건조기 화면으로 이동할 수 있습니다.

## Flutter에서 할 일

1. Firebase 프로젝트에 앱을 연결합니다: `dart pub global activate flutterfire_cli` → `flutterfire configure` (팀 Firebase 프로젝트 선택). `firebase_core`, `firebase_messaging` 패키지를 추가합니다.
2. 앱 시작 시 `Firebase.initializeApp()`, 알림 권한 요청(`FirebaseMessaging.instance.requestPermission()`, Android 13+ 포함).
3. **로그인 성공 직후** 토큰을 서버에 등록합니다(로그인 쿠키가 필요합니다).

   ```dart
   final token = await FirebaseMessaging.instance.getToken();
   await dio.post('/api/v1/push-tokens', data: {'token': token, 'platform': Platform.isIOS ? 'ios' : 'android'});
   FirebaseMessaging.instance.onTokenRefresh.listen((t) =>
       dio.post('/api/v1/push-tokens', data: {'token': t, 'platform': Platform.isIOS ? 'ios' : 'android'}));
   ```

4. **로그아웃 직전에** 토큰을 해제합니다. 그래야 로그아웃한 폰으로 알림이 가지 않습니다.

   ```dart
   await dio.delete('/api/v1/push-tokens', data: {'token': await FirebaseMessaging.instance.getToken()});
   await dio.post('/api/v1/logout');
   ```

5. 앱이 켜져 있을 때(포그라운드)는 Android가 알림을 자동으로 띄우지 않으므로 `FirebaseMessaging.onMessage`에서 `flutter_local_notifications`로 표시하거나 화면을 새로고침합니다.

## 참고

- 같은 폰에서 다른 계정으로 로그인해 토큰을 등록하면 토큰은 새 계정으로 옮겨집니다. 계정당 최근 10대까지 보관합니다.
- iOS로 보내려면 Apple 개발자 계정의 APNs 키를 Firebase 콘솔(프로젝트 설정 → 클라우드 메시징)에 올려야 합니다.
- 서버 설정: `FCM_SERVICE_ACCOUNT_JSON`(서비스 계정 키 JSON 전체). DB에는 `push_token` 테이블(마이그레이션 003)이 필요합니다.
