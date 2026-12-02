import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/core/api_client.dart';
import 'package:jhy_flutter_app/core/live_app_state.dart';
import 'package:jhy_flutter_app/core/push_service.dart';
import 'package:jhy_flutter_app/core/session.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_auth.dart';
import '../support/fake_repository.dart';

const _runEnd = {
  'type': 'run_end',
  'device_id': 'demo-01',
  'state': 'completed',
};

void main() {
  late FakeAuthRepository auth;
  late FakeRepository repo;
  late _RecordingState state;
  late _FakeTokenProvider tokens;
  late _RecordingNotifications notifications;
  late Session session;
  late PushService push;
  late Future<void>? registration;
  late Future<void>? expiration;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    auth = FakeAuthRepository();
    repo = FakeRepository();
    state = _RecordingState(
      repo: repo,
      prefs: await SharedPreferences.getInstance(),
    );
    tokens = _FakeTokenProvider();
    notifications = _RecordingNotifications();
    push = PushService(
      repo: repo,
      state: state,
      tokenProvider: tokens,
      localNotifications: notifications,
    );
    session = Session(auth: auth, state: state)
      ..afterLogin = (() => registration = push.register())
      ..beforeLogout = push.unregister
      ..onExpired = () =>
          unawaited(expiration = push.unregister(notifyServer: false));
    registration = null;
    expiration = null;
    addTearDown(() async {
      await push.dispose();
      await tokens.messages.close();
      await tokens.openedMessages.close();
      state.dispose();
      session.dispose();
    });
    await push.init();
  });

  Future<String?> login() => session.login(testUser.email, 'password1');

  test('포그라운드 FCM 알림도 시스템에 한 번 표시한다', () async {
    await login();
    await registration;
    tokens.messages.add(
      const RemoteMessage(
        data: _runEnd,
        notification: RemoteNotification(title: '건조 완료', body: '빨래를 꺼내세요.'),
      ),
    );

    expect(notifications.shown, [('건조 완료', '빨래를 꺼내세요.')]);
    expect(state.receivedPushes, [_runEnd]);
  });

  test('포그라운드 data-only 알림은 데이터의 제목과 본문을 표시한다', () async {
    await push.register();
    tokens.messages.add(
      const RemoteMessage(
        data: {..._runEnd, 'title': '건조 완료', 'body': '종료 안내'},
      ),
    );

    expect(notifications.shown, [('건조 완료', '종료 안내')]);
  });

  test('완료 알림 설정을 끄면 포그라운드 시스템 알림을 표시하지 않는다', () async {
    await login();
    await registration;
    state.completeNotifications = false;
    tokens.messages.add(const RemoteMessage(data: _runEnd));

    expect(notifications.shown, isEmpty);
    expect(state.receivedPushes, [_runEnd]);
  });

  test('백그라운드 data-only 메시지에 알림 문구를 만든다', () {
    final completed = backgroundRunEndNotification(
      const RemoteMessage(data: _runEnd),
    );
    final stopped = backgroundRunEndNotification(
      const RemoteMessage(
        data: {
          'type': 'run_end',
          'device_id': 'demo-01',
          'state': 'stopped',
          'body': '확인해 주세요.',
        },
      ),
    );

    expect(completed, (title: '건조가 끝났어요', body: '빨래를 꺼내 주세요.'));
    expect(stopped, (title: '건조가 중단됐어요', body: '확인해 주세요.'));
  });

  test('notification 블록이 있는 백그라운드 메시지는 로컬 표시를 생략한다', () {
    expect(
      backgroundRunEndNotification(
        const RemoteMessage(
          data: _runEnd,
          notification: RemoteNotification(title: '건조 완료'),
        ),
      ),
      isNull,
    );
  });

  test('실행 중 FCM 알림과 로컬 알림을 탭하면 상태와 알림함을 갱신한다', () async {
    await push.register();

    tokens.openedMessages.add(const RemoteMessage(data: _runEnd));
    notifications.onTap?.call();

    expect(state.refreshCount, 2);
    expect(state.notificationLoads, 2);
  });

  for (final useFcm in [true, false]) {
    test('${useFcm ? 'FCM' : '로컬'} 알림으로 실행하면 등록 시 상태와 알림함을 갱신한다', () async {
      await push.dispose();
      if (useFcm) {
        tokens.initialMessage = const RemoteMessage(data: _runEnd);
      } else {
        notifications.launchedFromTap = true;
      }
      push = PushService(
        repo: repo,
        state: state,
        tokenProvider: tokens,
        localNotifications: notifications,
      );
      await push.init();
      expect(state.refreshCount, 0);
      expect(state.notificationLoads, 0);

      await push.register();

      expect(state.refreshCount, 1);
      expect(state.notificationLoads, 1);
    });
  }

  for (final restore in [false, true]) {
    test('${restore ? '복원' : '로그인'} 상태를 토큰 등록 완료 전에 알린다', () async {
      final token = Completer<String?>();
      final tokenReadStarted = Completer<void>();
      late List<String> authCallsBeforeTokenRead;
      late String profileBeforeTokenRead;
      tokens.readToken = () {
        authCallsBeforeTokenRead = List.of(auth.calls);
        profileBeforeTokenRead = state.profileEmail;
        tokenReadStarted.complete();
        return token.future;
      };
      final notifications = <bool>[];
      session.addListener(() => notifications.add(session.restoring));

      final signIn = restore ? session.restore() : login();
      await tokenReadStarted.future;
      await Future<void>.delayed(Duration.zero);
      final notificationsWhileWaiting = List.of(notifications);
      final tokenCallsWhileWaiting = List.of(tokens.calls);
      final registeredWhileWaiting = List.of(repo.pushRegistered);
      token.complete('device-token');
      await signIn;
      await registration;

      expect(notificationsWhileWaiting, [false]);
      expect(authCallsBeforeTokenRead, [
        if (!restore) 'login:${testUser.email}',
        'me',
      ]);
      expect(profileBeforeTokenRead, testUser.email);
      expect(tokenCallsWhileWaiting, ['permission', 'getToken']);
      expect(registeredWhileWaiting, isEmpty);
      expect(repo.pushRegistered, ['device-token']);
    });
  }

  test('로그아웃할 때 서버 등록을 해제하고 기기 토큰을 한 번 삭제한다', () async {
    await login();
    await registration;
    final unregisteredAtDeletion = <String>[];
    final authCallsAtDeletion = <String>[];
    tokens.onDelete = () {
      unregisteredAtDeletion.addAll(repo.pushUnregistered);
      authCallsAtDeletion.addAll(auth.calls);
    };

    await session.logout();
    await expiration;

    expect(repo.pushUnregistered, ['device-token']);
    expect(unregisteredAtDeletion, ['device-token']);
    expect(authCallsAtDeletion, isNot(contains('logout')));
    expect(tokens.calls, ['permission', 'getToken', 'deleteToken']);
    expect(auth.calls.last, 'logout');
  });

  test('토큰 조회 중 로그아웃하면 토큰을 발급받은 뒤 기기에서 삭제한다', () async {
    final token = Completer<String?>();
    var issued = false;
    bool? issuedBeforeDeletion;
    tokens.readToken = () async {
      final value = await token.future;
      issued = true;
      return value;
    };
    tokens.onDelete = () => issuedBeforeDeletion = issued;
    final signIn = login();
    await Future<void>.delayed(Duration.zero);
    expect(tokens.calls, ['permission', 'getToken']);

    final logout = session.logout();
    await Future<void>.delayed(Duration.zero);
    final callsWhileReading = List.of(tokens.calls);
    token.complete('late-token');
    await signIn;
    await registration;
    await logout;
    await expiration;

    expect(callsWhileReading, ['permission', 'getToken']);
    expect(repo.pushRegistered, isEmpty);
    expect(repo.pushUnregistered, isEmpty);
    expect(issuedBeforeDeletion, isTrue);
    expect(tokens.calls, ['permission', 'getToken', 'deleteToken']);
  });

  test('로그아웃 후 수신한 메시지는 handlePush로 전달하지 않는다', () async {
    await login();
    await registration;
    tokens.messages.add(const RemoteMessage(data: {'id': 'before'}));
    expect(state.receivedPushes, [
      {'id': 'before'},
    ]);

    await session.logout();
    tokens.messages.add(const RemoteMessage(data: _runEnd));
    expect(state.receivedPushes, [
      {'id': 'before'},
    ]);
    expect(notifications.shown, isEmpty);
  });

  test('재시작 후 복원에서 401을 받으면 등록 없이 기기 토큰을 삭제한다', () async {
    auth.meError = const ApiException('만료', status: 401);

    await session.restore();
    await expiration;

    expect(registration, isNull);
    expect(tokens.calls, ['deleteToken']);
    expect(repo.pushRegistered, isEmpty);
    expect(repo.pushUnregistered, isEmpty);
  });

  for (final duringPermission in [false, true]) {
    test(
      '${duringPermission ? 'requestPermission' : 'getToken'} 예외 후 등록을 재시도한다',
      () async {
        final error = StateError('일시적 FCM 오류');
        if (duringPermission) {
          tokens.permissionError = error;
        } else {
          tokens.readToken = () async => throw error;
        }
        await expectLater(push.register(), throwsA(same(error)));

        tokens.permissionError = null;
        tokens.readToken = () async => 'retry-token';
        await push.register();

        expect(repo.pushRegistered, ['retry-token']);
      },
    );
  }

  test('afterLogin 예외를 로그에 남기고 로그인 상태를 유지한다', () async {
    final logs = <String?>[];
    final originalDebugPrint = debugPrint;
    addTearDown(() => debugPrint = originalDebugPrint);
    debugPrint = (message, {wrapWidth}) => logs.add(message);
    final error = StateError('푸시 등록 테스트 오류');
    tokens.readToken = () async => throw error;

    expect(await login(), isNull);
    await Future<void>.delayed(Duration.zero);

    expect(session.user, testUser);
    expect(logs, contains(contains(error.toString())));
  });
}

class _RecordingState extends LiveAppState {
  _RecordingState({required super.repo, required super.prefs});

  final receivedPushes = <Map<String, dynamic>>[];
  int refreshCount = 0;
  int notificationLoads = 0;

  @override
  Future<void> refresh({bool force = false}) async => refreshCount++;

  @override
  Future<void> loadNotifications() async => notificationLoads++;

  @override
  void handlePush(Map<String, dynamic> data, {String? title, String? body}) {
    receivedPushes.add(data);
  }
}

class _FakeTokenProvider implements PushTokenProvider {
  final calls = <String>[];
  final messages = StreamController<RemoteMessage>.broadcast(sync: true);
  final openedMessages = StreamController<RemoteMessage>.broadcast(sync: true);
  RemoteMessage? initialMessage;
  Future<String?> Function() readToken = () async => 'device-token';
  Object? permissionError;
  void Function()? onDelete;

  @override
  Future<bool> init() async => true;

  @override
  Stream<RemoteMessage> get onMessage => messages.stream;

  @override
  Stream<RemoteMessage> get onMessageOpenedApp => openedMessages.stream;

  @override
  Future<RemoteMessage?> getInitialMessage() async => initialMessage;

  @override
  Stream<String> get onTokenRefresh => const Stream.empty();

  @override
  Future<void> requestPermission() async {
    calls.add('permission');
    final error = permissionError;
    if (error != null) throw error;
  }

  @override
  Future<String?> getToken() {
    calls.add('getToken');
    return readToken();
  }

  @override
  Future<void> deleteToken() async {
    calls.add('deleteToken');
    onDelete?.call();
  }
}

class _RecordingNotifications implements PushLocalNotifications {
  final shown = <(String, String)>[];
  bool launchedFromTap = false;
  void Function()? onTap;

  @override
  Future<bool> init({void Function()? onTap}) async {
    this.onTap = onTap;
    return launchedFromTap;
  }

  @override
  Future<void> show(int id, String title, String body) async {
    shown.add((title, body));
  }
}
