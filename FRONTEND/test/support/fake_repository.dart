import 'package:jhy_flutter_app/core/api_client.dart';
import 'package:jhy_flutter_app/core/models.dart';
import 'package:jhy_flutter_app/core/repository.dart';

DeviceStatus device(
  String id, {
  String state = 'used',
  bool available = false,
  bool unavailable = false,
  bool communicationError = false,
  String? sensorError,
}) => DeviceStatus(
  deviceId: id,
  deviceName: '건조기 $id',
  state: state,
  available: available,
  unavailable: unavailable,
  online: !communicationError,
  communicationError: communicationError,
  sensorError: sensorError,
  subscriberCount: 0,
  lastSeenAt: DateTime.utc(2026, 12, 1, 15, 0),
  lastUpdatedAt: DateTime.utc(2026, 12, 1, 15, 0),
);

class FakeRepository implements Repository {
  List<DeviceStatus> deviceList = [];
  List<DeviceStatus> favoriteList = [];
  ApiException? devicesError;
  ApiException? subscribeError;
  ApiException? noticesError;
  List<Notice> noticeList = [];
  final List<String> subscribed = [];
  final List<String> unsubscribed = [];
  final List<String> favoriteAdded = [];
  final List<String> favoriteRemoved = [];
  final List<Map<String, String?>> inquiries = [];
  int poll = 5;
  List<DeviceStatus> subscriptionList = [];
  List<ServerNotification> notificationList = [];
  ApiException? notificationsError;
  ApiException? markNotificationsReadError;
  final List<List<String>?> notificationReadRequests = [];

  @override
  Future<List<DeviceStatus>> subscriptions() async => List.of(subscriptionList);

  @override
  Future<List<ServerNotification>> notifications({int limit = 50}) async {
    final error = notificationsError;
    if (error != null) throw error;
    return List.of(notificationList.take(limit));
  }

  @override
  Future<void> markNotificationsRead({List<String>? ids}) async {
    notificationReadRequests.add(ids == null ? null : List.of(ids));
    final error = markNotificationsReadError;
    if (error != null) throw error;
    notificationList = [
      for (final n in notificationList)
        if (n.read || (ids != null && !ids.contains(n.id)))
          n
        else
          ServerNotification(
            id: n.id,
            type: n.type,
            deviceId: n.deviceId,
            state: n.state,
            title: n.title,
            body: n.body,
            createdAt: n.createdAt,
            read: true,
          ),
    ];
  }

  @override
  Future<List<DeviceStatus>> devices() async {
    final error = devicesError;
    if (error != null) throw error;
    return List.of(deviceList);
  }

  @override
  Future<List<DeviceStatus>> favorites() async => List.of(favoriteList);

  @override
  Future<void> subscribe(String deviceId) async {
    final error = subscribeError;
    if (error != null) throw error;
    subscribed.add(deviceId);
  }

  @override
  Future<void> unsubscribe(String deviceId) async => unsubscribed.add(deviceId);

  @override
  Future<void> addFavorite(String deviceId) async =>
      favoriteAdded.add(deviceId);

  @override
  Future<void> removeFavorite(String deviceId) async =>
      favoriteRemoved.add(deviceId);

  @override
  Future<int> pollSeconds() async => poll;

  final List<String> pushRegistered = [];
  final List<String> pushUnregistered = [];

  @override
  Future<void> registerPushToken(String token) async =>
      pushRegistered.add(token);

  @override
  Future<void> unregisterPushToken(String token) async =>
      pushUnregistered.add(token);

  @override
  Future<List<Notice>> notices({bool pinnedOnly = false}) async {
    final error = noticesError;
    if (error != null) throw error;
    return [
      for (final notice in noticeList)
        if (!pinnedOnly || notice.pinned) notice,
    ];
  }

  @override
  Future<void> createInquiry({
    required String errorType,
    required String content,
    String? deviceId,
    String? title,
  }) async => inquiries.add({
    'error_type': errorType,
    'content': content,
    'device_id': deviceId,
    'title': title,
  });
}
