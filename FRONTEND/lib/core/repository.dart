import 'api_client.dart';
import 'models.dart';

/// 일반 사용자 화면이 쓰는 서버 기능. 테스트에서는 가짜로 바꿔 끼운다.
abstract class Repository {
  Future<List<DeviceStatus>> devices();
  Future<List<DeviceStatus>> favorites();

  /// 내가 신청한 알림(구독). 종료되면 서버가 풀고 목록에서 뺀다.
  Future<List<DeviceStatus>> subscriptions();

  /// 서버에 남은 알림 이력(최신순, 최대 100).
  Future<List<ServerNotification>> notifications({int limit = 50});
  Future<void> markNotificationsRead({List<String>? ids});
  Future<void> subscribe(String deviceId);
  Future<void> unsubscribe(String deviceId);
  Future<void> addFavorite(String deviceId);
  Future<void> removeFavorite(String deviceId);
  Future<int> pollSeconds();

  /// [pinnedOnly]면 홈 화면에 띄우는 고정 공지만.
  Future<List<Notice>> notices({bool pinnedOnly = false});
  Future<void> registerPushToken(String token);
  Future<void> unregisterPushToken(String token);
  Future<void> createInquiry({
    required String errorType,
    required String content,
    String? deviceId,
    String? title,
  });
}

class ApiRepository implements Repository {
  ApiRepository(this.api);

  final ApiClient api;

  List<DeviceStatus> _devices(List<dynamic> json) => [
    for (final item in json)
      DeviceStatus.fromJson(item as Map<String, dynamic>),
  ];

  @override
  Future<List<DeviceStatus>> devices() async =>
      _devices(await api.get<List<dynamic>>('/api/v1/devices'));

  @override
  Future<List<DeviceStatus>> favorites() async =>
      _devices(await api.get<List<dynamic>>('/api/v1/favorites'));

  @override
  Future<List<DeviceStatus>> subscriptions() async =>
      _devices(await api.get<List<dynamic>>('/api/v1/subscribe/list'));

  @override
  Future<List<ServerNotification>> notifications({int limit = 50}) async {
    final json = await api.get<List<dynamic>>(
      '/api/v1/notifications',
      query: {'limit': limit},
    );
    try {
      return [
        for (final item in json)
          ServerNotification.fromJson(item as Map<String, dynamic>),
      ];
    } on Object {
      throw const ApiException('알림 이력을 읽지 못했어요.');
    }
  }

  @override
  Future<void> markNotificationsRead({List<String>? ids}) async {
    if (ids == null) {
      await _markNotificationsRead();
      return;
    }
    for (var start = 0; start < ids.length; start += 100) {
      await _markNotificationsRead(ids.skip(start).take(100).toList());
    }
  }

  Future<void> _markNotificationsRead([List<String>? ids]) async {
    final json = await api.post<Map<String, dynamic>>(
      '/api/v1/notifications/read',
      body: ids == null ? null : {'ids': ids},
    );
    if (json['success'] != true) {
      throw const ApiException('알림을 읽음 처리하지 못했어요.');
    }
  }

  // 이미 구독 중이면 서버가 200 + success:false("잘못된 요청")를 준다. 결과적으로 구독 상태이므로 무시한다.
  @override
  Future<void> subscribe(String deviceId) async {
    await api.post<Object?>(
      '/api/v1/subscribe/add',
      body: {'device_id': deviceId},
    );
  }

  @override
  Future<void> unsubscribe(String deviceId) async {
    await api.delete<Object?>(
      '/api/v1/subscribe/delete',
      body: {'device_id': deviceId},
    );
  }

  @override
  Future<void> addFavorite(String deviceId) async {
    await api.post<Object?>('/api/v1/favorites', body: {'device_id': deviceId});
  }

  @override
  Future<void> removeFavorite(String deviceId) async {
    await api.delete<Object?>(
      '/api/v1/favorites/${Uri.encodeComponent(deviceId)}',
    );
  }

  @override
  Future<int> pollSeconds() async {
    final info = await api.get<Map<String, dynamic>>('/api/v1/info');
    return (info['poll_interval_seconds'] as int?) ?? 5;
  }

  @override
  Future<void> registerPushToken(String token) async {
    await api.post<Object?>(
      '/api/v1/push-tokens',
      body: {'token': token, 'platform': 'android'},
    );
  }

  @override
  Future<void> unregisterPushToken(String token) async {
    await api.delete<Object?>('/api/v1/push-tokens', body: {'token': token});
  }

  @override
  Future<List<Notice>> notices({bool pinnedOnly = false}) async => [
    for (final item in await api.get<List<dynamic>>(
      '/api/v1/notices',
      query: pinnedOnly ? {'pinned': 'true', 'limit': 5} : null,
    ))
      Notice.fromJson(item as Map<String, dynamic>),
  ];

  @override
  Future<void> createInquiry({
    required String errorType,
    required String content,
    String? deviceId,
    String? title,
  }) async {
    await api.post<Object?>(
      '/api/v1/inquiries',
      body: {
        'error_type': errorType,
        'content': content,
        'device_id': ?deviceId,
        'title': ?title,
      },
    );
  }
}
