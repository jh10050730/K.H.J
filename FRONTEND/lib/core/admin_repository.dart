import 'api_client.dart';
import 'models.dart';

/// 관리자 화면이 쓰는 서버 기능. 일반 사용자 계정으로는 403이 온다.
abstract class AdminRepository {
  Future<List<Notice>> notices();
  Future<void> createNotice({
    required String title,
    required String content,
    bool pinned = false,
  });
  Future<void> deleteNotice(String id);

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

  @override
  Future<List<Notice>> notices() async => [
    for (final item in await api.get<List<dynamic>>(
      '/api/v1/admin/notices',
      query: {'limit': 100},
    ))
      Notice.fromJson(item as Map<String, dynamic>),
  ];

  @override
  Future<void> createNotice({
    required String title,
    required String content,
    bool pinned = false,
  }) async {
    await api.post<Object?>(
      '/api/v1/admin/notices',
      body: {'title': title, 'content': content, 'pinned': pinned},
    );
  }

  @override
  Future<void> deleteNotice(String id) async {
    await api.delete<Object?>('/api/v1/admin/notices/${_id(id)}');
  }

  @override
  Future<List<Inquiry>> inquiries() async => [
    for (final item in await api.get<List<dynamic>>(
      '/api/v1/admin/inquiries',
      query: {'limit': 100},
    ))
      Inquiry.fromJson(item as Map<String, dynamic>),
  ];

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
    return [
      for (final item in json['state_changes'] as List<dynamic>)
        StateChange.fromJson(item as Map<String, dynamic>),
    ];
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
