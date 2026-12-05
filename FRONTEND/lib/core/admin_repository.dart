import 'package:flutter/foundation.dart';

import 'api_client.dart';
import 'models.dart';

/// 관리자 화면이 쓰는 서버 기능. 일반 사용자는 403, 세션이 없거나 만료되면 401.
abstract class AdminRepository {
  Future<List<Notice>> notices();

  /// 새 공지는 기본으로 홈 화면에 고정된다. 만든 공지를 돌려준다(사진을 이어 올릴 때 id가 필요하다).
  Future<Notice> createNotice({
    required String title,
    required String content,
    bool pinned = true,
  });
  Future<void> deleteNotice(String id);

  /// 공지 사진을 올리거나(바꾸거나) 뺀다. 공지 하나에 사진 한 장.
  Future<void> setNoticeImage(String id, Uint8List bytes);
  Future<void> deleteNoticeImage(String id);

  /// 홈 화면 공지로 고정하거나 푼다.
  Future<void> setNoticePinned(String id, bool pinned);

  Future<List<Inquiry>> inquiries();

  /// [status]는 unread · reviewing · resolved.
  Future<void> setInquiryStatus(String id, String status);

  Future<List<StateChange>> history(String deviceId);
  Future<void> setAvailability(
    String deviceId, {
    required bool unavailable,
    String? reason,
  });
}

class ApiAdminRepository implements AdminRepository {
  ApiAdminRepository(this.api);

  final ApiClient api;

  static String _id(String value) => Uri.encodeComponent(value);

  /// 응답 모양이 예상과 다르면(TypeError 등) 화면이 처리할 수 있는
  /// [ApiException]으로 바꾼다. 그대로 두면 목록이 '없음'으로 보이거나
  /// 로딩이 끝나지 않는다.
  static T _parse<T>(String what, T Function() parse) {
    try {
      return parse();
    } on Object catch (error, stack) {
      debugPrint('관리자 $what 응답 해석 실패: $error');
      debugPrintStack(stackTrace: stack);
      throw const ApiException('서버 응답을 이해하지 못했어요. 잠시 후 다시 시도해 주세요.');
    }
  }

  @override
  Future<List<Notice>> notices() async {
    final list = await api.get<List<dynamic>>(
      '/api/v1/admin/notices',
      query: {'limit': 100},
    );
    return _parse(
      '공지 목록',
      () => [
        for (final item in list) Notice.fromJson(item as Map<String, dynamic>),
      ],
    );
  }

  @override
  Future<Notice> createNotice({
    required String title,
    required String content,
    bool pinned = true,
  }) async {
    final json = await api.post<Map<String, dynamic>>(
      '/api/v1/admin/notices',
      body: {'title': title, 'content': content, 'pinned': pinned},
    );
    return Notice.fromJson(json);
  }

  @override
  Future<void> setNoticeImage(String id, Uint8List bytes) async {
    await api.putBytes<Object?>(
      '/api/v1/admin/notices/${_id(id)}/image',
      bytes,
      imageContentType(bytes),
    );
  }

  @override
  Future<void> deleteNoticeImage(String id) async {
    await api.delete<Object?>('/api/v1/admin/notices/${_id(id)}/image');
  }

  @override
  Future<void> deleteNotice(String id) async {
    await api.delete<Object?>('/api/v1/admin/notices/${_id(id)}');
  }

  @override
  Future<void> setNoticePinned(String id, bool pinned) async {
    await api.patch<Object?>(
      '/api/v1/admin/notices/${_id(id)}',
      body: {'pinned': pinned},
    );
  }

  @override
  Future<List<Inquiry>> inquiries() async {
    final list = await api.get<List<dynamic>>(
      '/api/v1/admin/inquiries',
      query: {'limit': 100},
    );
    return _parse(
      '문의 목록',
      () => [
        for (final item in list) Inquiry.fromJson(item as Map<String, dynamic>),
      ],
    );
  }

  @override
  Future<void> setInquiryStatus(String id, String status) async {
    await api.patch<Object?>(
      '/api/v1/admin/inquiries/${_id(id)}/status',
      body: {'status': status},
    );
  }

  @override
  Future<List<StateChange>> history(String deviceId) async {
    final json = await api.get<Map<String, dynamic>>(
      '/api/v1/admin/devices/${_id(deviceId)}/history',
      query: {'limit': 100},
    );
    return _parse(
      '건조 로그',
      () => [
        for (final item in json['state_changes'] as List<dynamic>)
          StateChange.fromJson(item as Map<String, dynamic>),
      ],
    );
  }

  @override
  Future<void> setAvailability(
    String deviceId, {
    required bool unavailable,
    String? reason,
  }) async {
    await api.patch<Object?>(
      '/api/v1/admin/devices/${_id(deviceId)}/availability',
      body: {'unavailable': unavailable, 'reason': ?reason},
    );
  }
}

/// 파일 앞부분으로 사진 형식을 고른다(서버도 같은 방법으로 다시 확인한다).
String imageContentType(List<int> bytes) {
  bool starts(List<int> sig) =>
      bytes.length >= sig.length &&
      [
        for (var i = 0; i < sig.length; i++) bytes[i] == sig[i],
      ].every((ok) => ok);
  if (starts(const [0x89, 0x50, 0x4e, 0x47])) return 'image/png';
  if (starts(const [0x47, 0x49, 0x46, 0x38])) return 'image/gif';
  if (starts(const [0x52, 0x49, 0x46, 0x46])) return 'image/webp';
  return 'image/jpeg';
}
