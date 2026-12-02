# 푸시 알림 (FCM) 앱 연동 안내

건조기를 **선택(알림 구독, `POST /api/v1/subscribe/add`)** 한 사용자는 가동이 끝나면 앱이 꺼져 있어도 알림을 받습니다.

| 서버 판정 | 제목 | 내용 예 |
| --- | --- | --- |
| `completed` (40분 이상 가동 후 멈춤) | 건조 완료 | 1번 건조기 건조가 끝났습니다. 빨래를 꺼내 주세요. |
| `stopped` (40분 미만에 멈춤) | 작동 중단 | 1번 건조기이(가) 작동을 멈췄습니다. |

푸시에는 `notification`(제목·내용) 블록과 `data` 블록을 함께 보냅니다. 그래서 앱이 꺼져 있거나 백그라운드일 때는 OS가 알림을 자동으로 띄웁니다.

`data`에는 `{"type": "run_end", "device_id": "dryer-01", "state": "completed", "notification_id": "<알림 이력 id>"}`가 들어 있습니다. 알림을 눌렀을 때 해당 건조기 화면으로 이동할 수 있고, `notification_id`는 `GET /api/v1/notifications`의 `id`와 같아서 중복을 거를 수 있습니다.

## 구독 목록과 알림 이력 (기기에 저장하지 않아도 됨)

- `GET /api/v1/subscribe/list`: 지금 내가 선택(알림 구독)한 건조기 목록. 형식은 `GET /api/v1/devices`와 같습니다. 가동이 끝나 알림을 보내면 선택이 풀려 목록에서 빠집니다.
- `GET /api/v1/notifications?limit=50`: 내가 받은 알림 이력(최신순, 기본 50개·최대 100개). 푸시가 꺼져 있거나 실패해도 남으므로 재설치하거나 다른 기기로 로그인해도 그대로 보입니다.

  ```json
  [{"id": "…", "type": "run_end", "device_id": "dryer-01", "state": "completed",
    "title": "건조 완료", "body": "1번 건조기 건조가 끝났습니다. 빨래를 꺼내 주세요.", "read": false,
    "created_at": "2026-12-02T09:10:00.000000Z"}]
  ```

- `POST /api/v1/notifications/read`: 읽음 처리. `{"ids": ["<id>", ...]}`(최대 100개)는 그 알림만, 본문을 생략하거나 `{}`면 내 알림 전부를 읽음으로 바꿉니다. 응답은 `{"success": true, "updated": <새로 읽음 처리된 수>}`입니다. 다른 기기에서도 같은 읽음 상태가 보입니다.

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
- 서버 설정: `FCM_SERVICE_ACCOUNT_JSON`(서비스 계정 키 JSON 전체). DB에는 `push_token`(마이그레이션 003), `notification`(마이그레이션 004, 005) 테이블이 필요합니다.
