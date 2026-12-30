import 'time.dart';

class DeviceStatus {
  const DeviceStatus({
    required this.deviceId,
    required this.deviceName,
    required this.state,
    required this.available,
    required this.unavailable,
    required this.online,
    required this.communicationError,
    required this.subscriberCount,
    this.unavailableReason,
    this.sensorError,
    this.lastUpdatedAt,
    this.lastSeenAt,
  });

  factory DeviceStatus.fromJson(Map<String, dynamic> json) => DeviceStatus(
    deviceId: json['device_id'] as String,
    deviceName: json['device_name'] as String,
    state: json['state'] as String,
    available: json['available'] as bool,
    unavailable: json['unavailable'] as bool,
    unavailableReason: json['unavailable_reason'] as String?,
    sensorError: json['sensor_error'] as String?,
    online: json['online'] as bool,
    communicationError: json['communication_error'] as bool,
    lastUpdatedAt: parseUtc(json['last_updated_at'] as String?),
    lastSeenAt: parseUtc(json['last_seen_at'] as String?),
    subscriberCount: json['subscriber_count'] as int,
  );

  final String deviceId;
  final String deviceName;

  /// used · not_used · paused · completed · stopped · error · unavailable · unknown
  final String state;
  final bool available;
  final bool unavailable;
  final String? unavailableReason;
  final String? sensorError;
  final bool online;
  final bool communicationError;
  final DateTime? lastUpdatedAt;
  final DateTime? lastSeenAt;
  final int subscriberCount;
}

/// 회원 성별. 남자는 남자 세탁실만, 여자는 여자 세탁실만 본다.
enum Gender {
  male('male', '남자'),
  female('female', '여자');

  const Gender(this.api, this.label);

  /// 서버 값(male·female).
  final String api;
  final String label;

  static Gender? fromApi(Object? value) => switch (value) {
    'male' => Gender.male,
    'female' => Gender.female,
    _ => null,
  };
}

class UserProfile {
  const UserProfile({
    required this.userId,
    required this.email,
    required this.name,
    required this.number,
    required this.isAdmin,
    this.gender,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
    userId: json['user_id'] as String,
    email: json['email'] as String,
    name: json['name'] as String,
    number: json['number'] as String,
    isAdmin: json['is_admin'] as bool,
    gender: Gender.fromApi(json['gender']),
  );

  final String userId;
  final String email;
  final String name;

  /// 학번 4자리(학년 1 + 반 1 + 번호 2).
  final String number;
  final bool isAdmin;

  /// 성별 도입 전에 가입한 계정은 null(세탁실을 모두 보여 준다).
  final Gender? gender;
}

class Notice {
  const Notice({
    required this.id,
    required this.title,
    required this.content,
    required this.pinned,
    required this.createdAt,
    required this.updatedAt,
    this.imageUrl,
  });

  factory Notice.fromJson(Map<String, dynamic> json) => Notice(
    id: json['id'] as String,
    title: json['title'] as String,
    content: json['content'] as String,
    pinned: json['pinned'] as bool,
    imageUrl: json['image_url'] as String?,
    createdAt: parseUtc(json['created_at'] as String)!,
    updatedAt: parseUtc(json['updated_at'] as String)!,
  );

  final String id;
  final String title;
  final String content;
  final bool pinned;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// 공지 사진의 서버 경로(예: `/api/v1/notices/<id>/image?v=...`). 사진이 없으면 null.
  final String? imageUrl;
}

class Reporter {
  const Reporter({
    required this.userId,
    required this.name,
    required this.number,
  });

  factory Reporter.fromJson(Map<String, dynamic> json) => Reporter(
    userId: json['user_id'] as String,
    name: json['name'] as String,
    number: json['number'] as String,
  );

  final String userId;
  final String name;
  final String number;
}

class Inquiry {
  const Inquiry({
    required this.id,
    required this.errorType,
    required this.title,
    required this.content,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.deviceId,
    this.reporter,
  });

  factory Inquiry.fromJson(Map<String, dynamic> json) => Inquiry(
    id: json['id'] as String,
    deviceId: json['device_id'] as String?,
    errorType: json['error_type'] as String,
    title: json['title'] as String,
    content: json['content'] as String,
    status: json['status'] as String,
    createdAt: parseUtc(json['created_at'] as String)!,
    updatedAt: parseUtc(json['updated_at'] as String)!,
    reporter: json['reporter'] == null
        ? null
        : Reporter.fromJson(json['reporter'] as Map<String, dynamic>),
  );

  final String id;
  final String? deviceId;
  final String errorType;
  final String title;
  final String content;

  /// unread · reviewing · resolved
  final String status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final Reporter? reporter;

  /// 상태만 바꾼 사본(관리자가 상태를 바꾼 직후 화면에 바로 반영할 때 쓴다).
  Inquiry withStatus(String value) => Inquiry(
    id: id,
    deviceId: deviceId,
    errorType: errorType,
    title: title,
    content: content,
    status: value,
    createdAt: createdAt,
    updatedAt: updatedAt,
    reporter: reporter,
  );
}

class StateChange {
  const StateChange({
    required this.id,
    required this.state,
    required this.createdAt,
    this.unavailableReason,
  });

  factory StateChange.fromJson(Map<String, dynamic> json) => StateChange(
    id: json['id'] as int,
    state: json['state'] as String,
    createdAt: parseUtc(json['created_at'] as String)!,
    unavailableReason: json['unavailable_reason'] as String?,
  );

  final int id;
  final String state;
  final DateTime createdAt;
  final String? unavailableReason;
}

/// 서버에 남은 알림 이력 한 건(`GET /notifications`).
class ServerNotification {
  const ServerNotification({
    required this.id,
    required this.type,
    required this.deviceId,
    required this.state,
    required this.title,
    required this.body,
    required this.createdAt,
    this.read = false,
  });

  factory ServerNotification.fromJson(Map<String, dynamic> json) =>
      ServerNotification(
        id: json['id'] as String,
        type: json['type'] as String,
        deviceId: json['device_id'] as String,
        state: json['state'] as String,
        title: json['title'] as String,
        body: json['body'] as String? ?? '',
        createdAt: parseUtc(json['created_at'] as String?)!,
        read: json['read'] == true,
      );

  final String id;
  final String type;
  final String deviceId;

  /// completed(건조 완료) · stopped(작동 중단)
  final String state;
  final String title;
  final String body;
  final DateTime createdAt;
  final bool read;

  bool get stopped => state == 'stopped';
}
