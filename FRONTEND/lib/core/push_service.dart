import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'live_app_state.dart';
import 'repository.dart';

abstract interface class PushTokenProvider {
  Future<bool> init();
  Stream<RemoteMessage> get onMessage;
  Stream<RemoteMessage> get onMessageOpenedApp;
  Future<RemoteMessage?> getInitialMessage();
  Stream<String> get onTokenRefresh;
  Future<void> requestPermission();
  Future<String?> getToken();
  Future<void> deleteToken();
}

class _FirebasePushTokenProvider implements PushTokenProvider {
  const _FirebasePushTokenProvider();

  @override
  Future<bool> init() async {
    if (!PushService.supported) return false;
    await Firebase.initializeApp();
    FirebaseMessaging.onBackgroundMessage(_onBackgroundPush);
    return true;
  }

  @override
  Stream<RemoteMessage> get onMessage => FirebaseMessaging.onMessage;

  @override
  Stream<RemoteMessage> get onMessageOpenedApp =>
      FirebaseMessaging.onMessageOpenedApp;

  @override
  Future<RemoteMessage?> getInitialMessage() =>
      FirebaseMessaging.instance.getInitialMessage();

  @override
  Stream<String> get onTokenRefresh =>
      FirebaseMessaging.instance.onTokenRefresh;

  @override
  Future<void> requestPermission() async {
    await FirebaseMessaging.instance.requestPermission();
  }

  @override
  Future<String?> getToken() => FirebaseMessaging.instance.getToken();

  @override
  Future<void> deleteToken() => FirebaseMessaging.instance.deleteToken();
}

abstract interface class PushLocalNotifications {
  /// 채널을 만들고, 알림을 탭해 앱을 새로 열었으면 true를 반환한다.
  Future<bool> init({VoidCallback? onTap});
  Future<void> show(int id, String title, String body);
}

class _AndroidPushLocalNotifications implements PushLocalNotifications {
  static const _channel = AndroidNotificationChannel(
    'dryer_done',
    '건조 완료 알림',
    importance: Importance.high,
    playSound: true,
    enableVibration: true,
  );
  static const _icon = 'ic_dryer_notification';
  final _plugin = FlutterLocalNotificationsPlugin();

  @override
  Future<bool> init({VoidCallback? onTap}) async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()!;
    await android.createNotificationChannel(_channel);
    // 백그라운드에서는 show에 아이콘을 전달하므로 Activity 초기화가 필요 없다.
    if (onTap == null) return false;
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings(_icon),
      ),
      onDidReceiveNotificationResponse: (_) => onTap(),
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    return launch?.didNotificationLaunchApp ?? false;
  }

  @override
  Future<void> show(int id, String title, String body) => _plugin.show(
    id: id,
    title: title,
    body: body,
    notificationDetails: NotificationDetails(
      android: AndroidNotificationDetails(
        _channel.id,
        _channel.name,
        icon: _icon,
        importance: _channel.importance,
        priority: Priority.high,
        playSound: _channel.playSound,
        enableVibration: _channel.enableVibration,
      ),
    ),
  );
}

String? _dataText(RemoteMessage message, String key) {
  final value = message.data[key];
  return value is String && value.trim().isNotEmpty ? value : null;
}

({String title, String body})? _runEndNotification(RemoteMessage message) {
  if (message.data['type'] != 'run_end') return null;
  final stopped = message.data['state'] == 'stopped';
  return (
    title:
        message.notification?.title ??
        _dataText(message, 'title') ??
        (stopped ? '건조가 중단됐어요' : '건조가 끝났어요'),
    body:
        message.notification?.body ??
        _dataText(message, 'body') ??
        '빨래를 꺼내 주세요.',
  );
}

/// notification 블록은 백그라운드에서 FCM이 직접 표시한다.
({String title, String body})? backgroundRunEndNotification(
  RemoteMessage message,
) => message.notification == null ? _runEndNotification(message) : null;

int _notificationId(RemoteMessage message) =>
    (message.messageId?.hashCode ?? DateTime.now().microsecondsSinceEpoch) &
    0x7fffffff;

@pragma('vm:entry-point')
Future<void> _onBackgroundPush(RemoteMessage message) async {
  final text = backgroundRunEndNotification(message);
  if (text == null) return;
  final notifications = _AndroidPushLocalNotifications();
  await notifications.init();
  await notifications.show(_notificationId(message), text.title, text.body);
}

/// 건조 종료 푸시(FCM, Android 전용).
///
/// - 로그인 직후 [register]로 기기 토큰을 서버에 등록하고, 로그아웃 직전 [unregister]로 해제한다.
/// - 앱이 켜져 있으면 [LiveAppState.handlePush]와 로컬 알림으로 처리한다.
/// - 백그라운드에서는 FCM 또는 로컬 알림으로 표시한다.
/// - `google-services.json`이 없거나 Firebase 초기화에 실패해도 앱은 푸시 없이 동작한다.
class PushService {
  PushService({
    required this.repo,
    required this.state,
    PushTokenProvider? tokenProvider,
    PushLocalNotifications? localNotifications,
  }) : _tokenProvider = tokenProvider ?? const _FirebasePushTokenProvider(),
       _localNotifications =
           localNotifications ?? _AndroidPushLocalNotifications();

  final Repository repo;
  final LiveAppState state;
  final PushTokenProvider _tokenProvider;
  final PushLocalNotifications _localNotifications;

  bool _ready = false;
  bool _localNotificationsReady = false;
  bool _openedFromNotification = false;
  bool _active = false;
  bool _needsTokenCleanup = false;
  int _generation = 0;
  String? _token;
  final List<StreamSubscription<Object?>> _subscriptions = [];
  StreamSubscription<String>? _tokenRefresh;
  Future<void>? _pendingTokenRead;
  Future<void> _pendingRegistration = Future.value();
  Future<void>? _cleanup;

  /// iOS는 유료 Apple 계정이 필요해 제외했다.
  static bool get supported => !kIsWeb && Platform.isAndroid;

  Future<void> init() async {
    if (_ready) return;
    try {
      if (!await _tokenProvider.init()) return;
    } on Object catch (error) {
      debugPrint('푸시를 쓸 수 없어요(Firebase 초기화 실패): $error');
      return;
    }
    _subscriptions
      ..add(
        _tokenProvider.onMessage.listen((message) {
          if (!_active) return;
          state.handlePush(
            message.data,
            title: message.notification?.title ?? _dataText(message, 'title'),
            body: message.notification?.body ?? _dataText(message, 'body'),
          );
          if (_localNotificationsReady && state.completeNotifications) {
            unawaited(_showForegroundNotification(message));
          }
        }),
      )
      ..add(
        _tokenProvider.onMessageOpenedApp.listen((_) => _onNotificationTap()),
      );
    try {
      _openedFromNotification = await _localNotifications.init(
        onTap: _onNotificationTap,
      );
      _localNotificationsReady = true;
    } on Object {
      debugPrint('로컬 알림 초기화 실패');
    }
    try {
      if (await _tokenProvider.getInitialMessage() != null) {
        _openedFromNotification = true;
      }
    } on Object {
      debugPrint('FCM 앱 실행 알림 확인 실패');
    }
    _ready = true;
    _needsTokenCleanup = true;
  }

  Future<void> _showForegroundNotification(RemoteMessage message) async {
    final text = _runEndNotification(message);
    if (text == null) return;
    try {
      await _localNotifications.show(
        _notificationId(message),
        text.title,
        text.body,
      );
    } on Object {
      debugPrint('포그라운드 알림 표시 실패');
    }
  }

  void _onNotificationTap() {
    if (!_active) return;
    unawaited(state.refresh());
    unawaited(state.loadNotifications());
  }

  /// 알림 권한을 묻고 토큰을 서버에 등록한다.
  Future<void> register() async {
    if (!_ready || _active) return;
    _active = true;
    if (_openedFromNotification) {
      _openedFromNotification = false;
      _onNotificationTap();
    }
    final generation = ++_generation;
    await _cleanup;
    if (generation != _generation) return;
    _needsTokenCleanup = true;
    try {
      await _tokenProvider.requestPermission();
      if (generation != _generation) return;
      final tokenRead = _tokenProvider.getToken();
      // 삭제는 토큰 조회가 끝난 뒤 실행한다. 조회 오류는 register 호출에 전달한다.
      _pendingTokenRead = tokenRead.then<void>((_) {}, onError: (Object _) {});
      final token = await tokenRead;
      if (generation != _generation) return;
      _tokenRefresh = _tokenProvider.onTokenRefresh.listen(
        (fresh) => _registerToken(fresh, generation),
      );
      if (token != null) await _registerToken(token, generation);
    } on Object {
      if (generation == _generation) _active = false;
      rethrow;
    }
  }

  Future<void> _registerToken(String token, int generation) {
    return _pendingRegistration = _pendingRegistration.then((_) async {
      if (generation != _generation || _token == token) return;
      try {
        await repo.registerPushToken(token);
        _token = token;
      } on Object {
        debugPrint('푸시 토큰 등록 실패');
      }
    });
  }

  /// 기기 토큰을 삭제하고, 요청받으면 서버 등록도 해제한다.
  Future<void> unregister({bool notifyServer = true}) {
    _openedFromNotification = false;
    if (!_active && !_needsTokenCleanup) return _cleanup ?? Future.value();
    _active = false;
    _generation++;
    if (!_needsTokenCleanup) return _cleanup ?? Future.value();
    _needsTokenCleanup = false;
    final subscription = _tokenRefresh;
    _tokenRefresh = null;
    return _cleanup = _removeToken(subscription, notifyServer: notifyServer);
  }

  Future<void> _removeToken(
    StreamSubscription<String>? subscription, {
    required bool notifyServer,
  }) async {
    await subscription?.cancel();
    await _pendingTokenRead;
    _pendingTokenRead = null;
    await _pendingRegistration;
    final token = _token;
    _token = null;
    try {
      if (notifyServer && token != null) await repo.unregisterPushToken(token);
    } on Object {
      debugPrint('서버에서 푸시 토큰 해제 실패');
    } finally {
      try {
        await _tokenProvider.deleteToken();
      } on Object {
        debugPrint('기기에서 푸시 토큰 삭제 실패');
      }
    }
  }

  Future<void> dispose() async {
    _active = false;
    _generation++;
    await _tokenRefresh?.cancel();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();
  }
}
