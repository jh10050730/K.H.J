import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'layout.dart';
import 'models.dart';
import 'repository.dart';

export 'layout.dart' show DryerRef;

enum KhjNotificationKind { subscribed, done, stopped }

/// 화면 위에서 내려오는 K.H.J 알림 배너 한 건.
class KhjNotification {
  const KhjNotification({
    required this.kind,
    required this.title,
    required this.receivedAt,
    this.dryer,
    this.subtitle,
    this.id,
    this.read = false,
  });

  factory KhjNotification.fromJson(Map<String, dynamic> json) {
    final room = json['room'] as int?;
    final number = json['number'] as int?;
    return KhjNotification(
      kind: KhjNotificationKind.values.byName(json['kind'] as String),
      title: json['title'] as String,
      subtitle: json['subtitle'] as String?,
      dryer: room == null || number == null ? null : DryerRef(room, number),
      receivedAt: DateTime.parse(json['at'] as String),
      id: json['id'] as String?,
      read: json['read'] == true,
    );
  }

  final KhjNotificationKind kind;
  final String title;
  final String? subtitle;
  final DryerRef? dryer;
  final DateTime receivedAt;
  final String? id;
  final bool read;

  bool get isReceived => kind != KhjNotificationKind.subscribed;

  KhjNotification _asRead() => KhjNotification(
    id: id,
    kind: kind,
    title: title,
    subtitle: subtitle,
    dryer: dryer,
    receivedAt: receivedAt,
    read: true,
  );

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'title': title,
    'subtitle': subtitle,
    'room': dryer?.room,
    'number': dryer?.number,
    'at': receivedAt.toIso8601String(),
    'id': id,
    'read': read,
  };
}

/// 지도 한 자리가 지금 어떻게 보여야 하는지.
enum MachineView { available, using, unavailable, unlinked, commError }

const _unlinkedMessage = '아직 서버에 연결되지 않은 건조기예요.';
const _idleStates = {'completed', 'stopped', 'not_used'};
const _notificationMatchWindow = Duration(minutes: 2);
const _inboxLimit = 50;

/// 서버 상태 + 기기에 저장한 값(구독·알림함·설정)을 화면에 내주는 상태.
class LiveAppState extends ChangeNotifier {
  LiveAppState({
    required this.repo,
    required this.prefs,
    Map<String, String> deviceIds = kDeviceIds,
    DateTime Function()? now,
  }) : _deviceIds = deviceIds,
       _now = now ?? DateTime.now {
    for (final id in prefs.getStringList(_kSubscribed) ?? const <String>[]) {
      final dryer = _dryerFor(id);
      if (dryer != null) alerts.add(dryer);
    }
    completeNotifications = prefs.getBool('completeNotifications') ?? true;
    notificationSound = prefs.getBool('notificationSound') ?? false;
    vibration = prefs.getBool('vibration') ?? true;
    quietHours = prefs.getBool('quietHours') ?? true;
    reminderMinutes = prefs.getInt('reminderMinutes') ?? 3;
    _themeMode = switch (prefs.get(_kThemeMode)) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    for (final raw in prefs.getStringList(_kInbox) ?? const <String>[]) {
      try {
        inbox.add(
          KhjNotification.fromJson(jsonDecode(raw) as Map<String, dynamic>),
        );
      } on Object {
        // 깨진 항목은 건너뛴다.
      }
    }
  }

  static const _kSubscribed = 'subscribedIds';
  static const _kInbox = 'inbox';
  static const _kThemeMode = 'themeMode';
  static const _kOwner = 'notificationOwner';

  final Repository repo;
  final SharedPreferences prefs;
  final Map<String, String> _deviceIds;
  final DateTime Function() _now;

  Map<String, DeviceStatus> devices = {};
  final Set<DryerRef> alerts = {};
  final Set<DryerRef> favorites = {};
  final Set<DryerRef> reports = {};
  final List<KhjNotification> inbox = [];
  KhjNotification? banner;

  String profileName = '';
  String profileEmail = '';

  bool completeNotifications = true;
  bool notificationSound = false;
  bool vibration = true;
  bool quietHours = true;
  int reminderMinutes = 3;
  late ThemeMode _themeMode;
  ThemeMode get themeMode => _themeMode;

  static const _kAutoLogin = 'autoLogin';

  /// 로그인 화면의 '자동 로그인' 체크 상태. 아직 고른 적이 없으면 null.
  bool? get autoLogin => prefs.getBool(_kAutoLogin);
  set autoLogin(bool? value) {
    if (value == null) {
      prefs.remove(_kAutoLogin);
    } else {
      prefs.setBool(_kAutoLogin, value);
    }
  }

  /// 마지막 조회가 실패했으면 사용자에게 보여 줄 메시지.
  String? loadError;
  bool loading = false;

  bool _initialized = false;
  bool _refreshing = false;
  bool _disposed = false;
  int _pollGeneration = 0;
  int _userGeneration = 0;
  int _notificationVersion = 0;
  Completer<void>? _readingNotifications;
  final Map<String, String> _lastState = {};
  Timer? _pollTimer;
  Timer? _bannerTimer;

  String? _idFor(DryerRef dryer) => _deviceIds[dryer.key];

  /// 이 자리에 연결된 서버 장치 ID(없으면 미연결).
  String? deviceIdOf(DryerRef dryer) => _idFor(dryer);

  DryerRef? _dryerFor(String deviceId) {
    for (final entry in _deviceIds.entries) {
      if (entry.value != deviceId) continue;
      final parts = entry.key.split(':');
      return DryerRef(int.parse(parts[0]), int.parse(parts[1]));
    }
    return null;
  }

  DeviceStatus? statusOf(DryerRef dryer) {
    final id = _idFor(dryer);
    return id == null ? null : devices[id];
  }

  MachineView viewOf(DryerRef dryer) {
    final status = statusOf(dryer);
    if (status == null) return MachineView.unlinked;
    if (status.communicationError) return MachineView.commError;
    if (status.unavailable || status.sensorError != null) {
      return MachineView.unavailable;
    }
    if (status.available) return MachineView.available;
    if (status.state == 'used' || status.state == 'paused') {
      return MachineView.using;
    }
    return MachineView.unavailable;
  }

  bool hasAlert(DryerRef dryer) => alerts.contains(dryer);
  bool isFavorite(DryerRef dryer) => favorites.contains(dryer);
  bool isReported(DryerRef dryer) => reports.contains(dryer);

  int get receivedAlertCount => inbox.where((n) => n.isReceived).length;

  int get unreadCount => inbox.where((n) => n.isReceived && !n.read).length;

  List<DryerRef> get visibleAlerts => _latest(alerts, 2);
  List<DryerRef> get visibleFavorites => _latest(favorites, 3);

  List<DryerRef> _latest(Set<DryerRef> source, int count) {
    final items = source.toList();
    if (items.length <= count) return items;
    return items.sublist(items.length - count);
  }

  // ───────── 조회 ─────────

  /// [force]면 진행 중인 조회가 끝나길 기다렸다가 한 번 더 조회한다
  /// (방금 바꾼 상태가 늦게 도착한 이전 응답에 덮이지 않게).
  Future<void> refresh({bool force = false}) async {
    if (force) {
      while (_refreshing && !_disposed) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
    if (_refreshing || _disposed) return;
    final generation = _userGeneration;
    _refreshing = true;
    loading = !_initialized;
    try {
      final list = await repo.devices();
      if (_disposed || generation != _userGeneration) return;
      devices = {for (final d in list) d.deviceId: d};
      loadError = null;
      _reconcile();
      // 고정 공지는 자주 바뀌지 않으니 1분에 한 번만 다시 받는다.
      final noticesAt = _homeNoticesAt;
      if (noticesAt == null ||
          _now().difference(noticesAt) > const Duration(minutes: 1)) {
        unawaited(loadHomeNotices());
      }
    } on ApiException catch (error) {
      if (generation == _userGeneration) loadError = error.message;
    } finally {
      _refreshing = false;
      loading = false;
      _notify();
    }
  }

  /// 로그인·복원 직후 계정 데이터(즐겨찾기·알림 신청·알림 이력)를 서버에서 받는다.
  Future<void> loadAccount() async {
    await Future.wait([
      loadFavorites(),
      loadSubscriptions(),
      loadNotifications(),
      loadHomeNotices(),
    ]);
  }

  /// 홈 화면 위쪽에 띄우는 공지. 관리자가 홈에 고정한 공지가 있으면 그것들,
  /// 없으면 가장 최근 공지 하나.
  List<Notice> homeNotices = const [];
  DateTime? _homeNoticesAt;

  Future<void> loadHomeNotices() async {
    _homeNoticesAt = _now();
    try {
      // 서버는 고정 공지를 먼저, 그다음 최신순으로 준다.
      final list = await repo.notices();
      if (_disposed) return;
      final pinned = [
        for (final n in list)
          if (n.pinned) n,
      ];
      homeNotices = pinned.isNotEmpty
          ? pinned.take(5).toList()
          : list.take(1).toList();
      _notify();
    } on ApiException catch (error) {
      // 공지는 보조 정보라 실패해도 홈은 그대로 쓴다(다음 주기에 다시 받는다).
      debugPrint('홈 공지 불러오기 실패: ${error.message}');
    }
  }

  /// 서버 구독 목록이 기준이다(기기 저장은 다음 실행 전까지의 캐시).
  Future<void> loadSubscriptions() async {
    final generation = _userGeneration;
    try {
      final list = await repo.subscriptions();
      if (generation != _userGeneration) return;
      alerts
        ..clear()
        ..addAll([for (final d in list) ?_dryerFor(d.deviceId)]);
      _saveSubscribed();
      _notify();
    } on ApiException catch (error) {
      debugPrint('구독 목록 조회 실패: ${error.message}');
    }
  }

  /// 서버 이력을 합치고 아직 서버 목록에 없는 로컬 알림도 보존한다.
  Future<void> loadNotifications() async {
    final generation = _userGeneration;
    while (_readingNotifications != null) {
      await _readingNotifications!.future;
      if (_disposed || generation != _userGeneration) return;
    }
    final version = ++_notificationVersion;
    try {
      final list = await repo.notifications();
      if (_disposed ||
          generation != _userGeneration ||
          version != _notificationVersion) {
        return;
      }
      final byId = {
        for (final n in list)
          n.id: KhjNotification(
            id: n.id,
            kind: n.stopped
                ? KhjNotificationKind.stopped
                : KhjNotificationKind.done,
            title: n.title,
            subtitle: n.body.isEmpty ? null : n.body,
            dryer: _dryerFor(n.deviceId),
            receivedAt: n.createdAt,
            read: n.read,
          ),
      };
      final matchedIds = <String>{};
      final unmatched = <KhjNotification>[];
      for (final n in inbox) {
        final id = n.id;
        if (id != null && byId.containsKey(id)) continue;
        if (id == null && n.isReceived && n.dryer != null) {
          // 폴링 알림에는 ID가 없으므로 가까운 서버 항목 하나와만 대응시킨다.
          String? match;
          var nearest = _notificationMatchWindow;
          for (final entry in byId.entries) {
            final server = entry.value;
            if (matchedIds.contains(entry.key) ||
                server.dryer != n.dryer ||
                server.kind != n.kind) {
              continue;
            }
            final distance = server.receivedAt.difference(n.receivedAt).abs();
            if (distance >= nearest) continue;
            nearest = distance;
            match = entry.key;
          }
          if (match != null) {
            matchedIds.add(match);
            continue;
          }
        }
        unmatched.add(n);
      }
      final merged = [...byId.values, ...unmatched]
        ..sort((a, b) => b.receivedAt.compareTo(a.receivedAt));
      inbox
        ..clear()
        ..addAll(merged.take(_inboxLimit));
      _saveInbox();
      _notify();
    } on ApiException catch (error) {
      debugPrint('알림 이력 조회 실패: ${error.message}');
    }
  }

  Future<void> markNotificationRead(KhjNotification notification) =>
      _markNotificationsRead(notification);

  Future<void> markAllNotificationsRead() => _markNotificationsRead();

  Future<void> _markNotificationsRead([KhjNotification? notification]) async {
    final generation = _userGeneration;
    while (_readingNotifications != null) {
      await _readingNotifications!.future;
      if (_disposed || generation != _userGeneration) return;
    }
    if (_disposed) return;

    final id = notification?.id;
    final previous = <KhjNotification, KhjNotification>{};
    for (var i = 0; i < inbox.length; i++) {
      final n = inbox[i];
      if (!n.isReceived || n.read) continue;
      if (notification != null &&
          (id == null ? n != notification : n.id != id)) {
        continue;
      }
      final updated = n._asRead();
      inbox[i] = updated;
      previous[updated] = n;
    }
    if (previous.isEmpty) return;

    final pending = _readingNotifications = Completer<void>();
    _notificationVersion++;
    _notify();
    try {
      if (notification == null || id != null) {
        await repo.markNotificationsRead(ids: id == null ? null : [id]);
      }
      if (!_disposed && generation == _userGeneration) _saveInbox();
    } on ApiException catch (error) {
      if (_disposed || generation != _userGeneration) return;
      for (var i = 0; i < inbox.length; i++) {
        inbox[i] = previous[inbox[i]] ?? inbox[i];
      }
      _saveInbox();
      debugPrint('알림 읽음 처리 실패: ${error.message}');
      _notify();
    } finally {
      if (_readingNotifications == pending) _readingNotifications = null;
      pending.complete();
    }
  }

  Future<void> loadFavorites() async {
    final generation = _userGeneration;
    try {
      final list = await repo.favorites();
      if (generation != _userGeneration) return;
      favorites
        ..clear()
        ..addAll([for (final d in list) ?_dryerFor(d.deviceId)]);
      _notify();
    } on ApiException catch (error) {
      if (generation != _userGeneration) return;
      loadError = error.message;
      _notify();
    }
  }

  /// 새 상태를 받아 구독을 정리한다. 처음 받은 상태에서는 조용히, 그 뒤에는 알린다.
  void _reconcile() {
    final firstLoad = !_initialized;
    _initialized = true;
    for (final dryer in alerts.toList()) {
      final id = _idFor(dryer)!;
      final current = devices[id]?.state;
      final previous = _lastState[id];
      final ended = current != null && _idleStates.contains(current);
      if (!ended) continue;
      alerts.remove(dryer);
      if (!firstLoad && (previous == 'used' || previous == 'paused')) {
        _notifyEnded(dryer, current);
      }
    }
    _lastState
      ..clear()
      ..addEntries([
        for (final d in devices.values) MapEntry(d.deviceId, d.state),
      ]);
    _saveSubscribed();
  }

  void _notifyEnded(DryerRef dryer, String state) {
    if (!completeNotifications) return;
    final stopped = state == 'stopped';
    _show(
      KhjNotification(
        kind: stopped ? KhjNotificationKind.stopped : KhjNotificationKind.done,
        title: stopped
            ? '${dryer.machineName} 작동이 멈췄어요'
            : '${dryer.machineName} 건조가 끝났어요',
        subtitle: stopped
            ? '${dryer.roomName} · 세탁물을 확인해 주세요'
            : '${dryer.roomName} · 사용 가능',
        dryer: dryer,
        receivedAt: _now(),
      ),
    );
  }

  Future<void> startPolling() async {
    stopPolling();
    final generation = _pollGeneration;
    var seconds = 5;
    try {
      seconds = await repo.pollSeconds();
    } on ApiException {
      // 기본 5초.
    }
    if (_disposed || generation != _pollGeneration) return;
    unawaited(refresh());
    _pollTimer = Timer.periodic(
      Duration(seconds: seconds < 1 ? 5 : seconds),
      (_) => refresh(),
    );
  }

  void stopPolling() {
    _pollGeneration++;
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  // ───────── 사용자 동작 (오류 메시지를 돌려주고, 성공이면 null) ─────────

  Future<String?> toggleAlert(DryerRef dryer) async {
    final id = _idFor(dryer);
    if (id == null) return _unlinkedMessage;
    final generation = _userGeneration;
    try {
      if (alerts.contains(dryer)) {
        await repo.unsubscribe(id);
        if (generation != _userGeneration) return null;
        alerts.remove(dryer);
        _showSubscription('완료 알림을 해제했어요.', dryer);
      } else {
        await repo.subscribe(id);
        if (generation != _userGeneration) return null;
        alerts.add(dryer);
        _showSubscription('완료 알림을 신청했어요.', dryer);
      }
    } on ApiException catch (error) {
      return error.message;
    }
    _saveSubscribed();
    _notify();
    return null;
  }

  int? _favoriteUpdateGeneration;

  Future<String?> toggleFavorite(DryerRef dryer) async {
    final id = _idFor(dryer);
    if (id == null) return _unlinkedMessage;
    final generation = _userGeneration;
    if (_disposed || _favoriteUpdateGeneration == generation) return null;
    _favoriteUpdateGeneration = generation;

    final wasFavorite = favorites.contains(dryer);
    // 실패하면 마이페이지에 표시되는 즐겨찾기 순서까지 복구한다.
    final previousFavorites = wasFavorite ? favorites.toList() : null;
    if (wasFavorite) {
      favorites.remove(dryer);
    } else {
      favorites.add(dryer);
    }
    _notify();

    var saved = false;
    try {
      if (wasFavorite) {
        await repo.removeFavorite(id);
      } else {
        await repo.addFavorite(id);
      }
      saved = true;
    } on ApiException catch (error) {
      if (!_disposed && generation == _userGeneration) return error.message;
    } finally {
      if (_favoriteUpdateGeneration == generation) {
        _favoriteUpdateGeneration = null;
      }
      if (!saved && !_disposed && generation == _userGeneration) {
        if (previousFavorites == null) {
          favorites.remove(dryer);
        } else {
          favorites
            ..clear()
            ..addAll(previousFavorites);
        }
        _notify();
      }
    }
    return null;
  }

  Future<String?> report(DryerRef dryer, {String? reason}) async {
    final id = _idFor(dryer);
    if (id == null) return _unlinkedMessage;
    final generation = _userGeneration;
    final machine = '${dryer.roomName} ${dryer.machineName}';
    final reportReason = reason?.trim();
    try {
      await repo.createInquiry(
        errorType: '고장',
        deviceId: id,
        title: '$machine 고장 신고',
        content: reportReason == null || reportReason.isEmpty
            ? '$machine 건조기에 문제가 있다고 신고했습니다.'
            : '$machine 건조기 고장 신고: $reportReason',
      );
    } on ApiException catch (error) {
      return error.message;
    }
    if (generation != _userGeneration) return null;
    reports.add(dryer);
    _notify();
    return null;
  }

  /// 푸시로 받은 알림을 알림함에 쌓고 배너로 띄운다.
  void addPush({
    required String deviceId,
    required String title,
    String? id,
    String? subtitle,
    KhjNotificationKind kind = KhjNotificationKind.done,
  }) {
    final dryer = _dryerFor(deviceId);
    final now = _now();
    final duplicate = inbox.any(
      (n) => id != null
          ? n.id == id
          : dryer != null &&
                n.dryer == dryer &&
                n.isReceived &&
                now.difference(n.receivedAt).abs() < _notificationMatchWindow,
    );
    if (duplicate || !completeNotifications) {
      alerts.remove(dryer);
      _saveSubscribed();
      _notify();
      return;
    }
    _show(
      KhjNotification(
        id: id,
        kind: kind,
        title: title,
        subtitle: subtitle,
        dryer: dryer,
        receivedAt: now,
      ),
    );
    if (dryer != null) {
      alerts.remove(dryer);
      _saveSubscribed();
    }
    _notify();
  }

  /// FCM의 건조 종료 상태와 서버 알림 ID를 처리한다.
  void handlePush(Map<String, dynamic> data, {String? title, String? body}) {
    final deviceId = data['device_id'];
    if (data['type'] != 'run_end' || deviceId is! String) {
      unawaited(refresh());
      return;
    }
    final stopped = data['state'] == 'stopped';
    final id = data['notification_id'];
    final dryer = _dryerFor(deviceId);
    final name = dryer?.machineName ?? deviceId;
    addPush(
      deviceId: deviceId,
      id: id is String && id.isNotEmpty ? id : null,
      kind: stopped ? KhjNotificationKind.stopped : KhjNotificationKind.done,
      title: title ?? '$name ${stopped ? '건조가 중단됐어요' : '건조가 끝났어요'}',
      subtitle: body ?? dryer?.roomName,
    );
    unawaited(refresh());
  }

  // ───────── 프로필·설정 ─────────

  void bindUser(UserProfile profile, {required bool restored}) {
    final owner = prefs.getString(_kOwner);
    // A verified saved session can claim data written by earlier app versions.
    if (owner != profile.userId && !(owner == null && restored)) {
      clearUserData();
    }
    prefs.setString(_kOwner, profile.userId);
    setProfile(name: profile.name, email: profile.email);
  }

  void setProfile({required String name, required String email}) {
    profileName = name;
    profileEmail = email;
    _notify();
  }

  void updateProfile({required String name, required String email}) =>
      setProfile(name: name, email: email);

  /// 로그아웃 때 개인 데이터를 비운다(설정은 기기 것이라 둔다).
  void clearUserData() {
    _userGeneration++;
    _readingNotifications = null;
    stopPolling();
    _bannerTimer?.cancel();
    alerts.clear();
    favorites.clear();
    reports.clear();
    inbox.clear();
    banner = null;
    profileName = '';
    profileEmail = '';
    prefs
      ..remove(_kOwner)
      ..remove(_kSubscribed)
      ..remove(_kInbox);
    _notify();
  }

  void setCompleteNotifications(bool value) => _setBool(
    'completeNotifications',
    value,
    (v) => completeNotifications = v,
  );
  void setNotificationSound(bool value) =>
      _setBool('notificationSound', value, (v) => notificationSound = v);
  void setVibration(bool value) =>
      _setBool('vibration', value, (v) => vibration = v);
  void setQuietHours(bool value) =>
      _setBool('quietHours', value, (v) => quietHours = v);

  Future<void> setThemeMode(ThemeMode value) async {
    if (_themeMode == value) return;
    _themeMode = value;
    final saved = prefs.setString(_kThemeMode, value.name);
    _notify();
    await saved;
  }

  void setReminderMinutes(int value) {
    reminderMinutes = value;
    prefs.setInt('reminderMinutes', value);
    _notify();
  }

  void _setBool(String key, bool value, void Function(bool) assign) {
    assign(value);
    prefs.setBool(key, value);
    _notify();
  }

  // ───────── 배너·저장 ─────────

  void _showSubscription(String title, DryerRef dryer) => _show(
    KhjNotification(
      kind: KhjNotificationKind.subscribed,
      title: title,
      dryer: dryer,
      receivedAt: _now(),
    ),
    keepInInbox: false,
  );

  void _show(KhjNotification notification, {bool keepInInbox = true}) {
    if (keepInInbox) {
      inbox.insert(0, notification);
      if (inbox.length > _inboxLimit) {
        inbox.removeRange(_inboxLimit, inbox.length);
      }
      _saveInbox();
    }
    banner = notification;
    _bannerTimer?.cancel();
    _bannerTimer = Timer(const Duration(seconds: 4), dismissBanner);
  }

  void dismissBanner() {
    _bannerTimer?.cancel();
    if (banner == null) return;
    banner = null;
    _notify();
  }

  void _saveInbox() {
    prefs.setStringList(_kInbox, [
      for (final n in inbox) jsonEncode(n.toJson()),
    ]);
  }

  void _saveSubscribed() {
    prefs.setStringList(_kSubscribed, [
      for (final dryer in alerts) ?_idFor(dryer),
    ]);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    stopPolling();
    _bannerTimer?.cancel();
    super.dispose();
  }
}
