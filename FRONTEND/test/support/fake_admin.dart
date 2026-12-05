import 'dart:typed_data';

import 'package:jhy_flutter_app/core/admin_repository.dart';
import 'package:jhy_flutter_app/core/api_client.dart';
import 'package:jhy_flutter_app/core/models.dart';

Inquiry inquiry(
  String id, {
  String title = '건조기가 고장 났어요',
  String content = '이상한 소리가 나요.',
  String status = 'unread',
  String? deviceId = 'demo-01',
  Reporter? reporter = const Reporter(
    userId: 'u1',
    name: '김예준',
    number: '2416',
  ),
}) => Inquiry(
  id: id,
  deviceId: deviceId,
  errorType: '고장',
  title: title,
  content: content,
  status: status,
  createdAt: DateTime.utc(2026, 12, 1, 15, 30),
  updatedAt: DateTime.utc(2026, 12, 1, 15, 30),
  reporter: reporter,
);

class FakeAdminRepository implements AdminRepository {
  List<Notice> noticeList = [];
  List<Inquiry> inquiryList = [];
  List<StateChange> historyList = [];
  ApiException? error;
  final List<String> calls = [];

  void _check() {
    final e = error;
    if (e != null) throw e;
  }

  @override
  Future<List<Notice>> notices() async {
    _check();
    return List.of(noticeList);
  }

  @override
  Future<Notice> createNotice({
    required String title,
    required String content,
    bool pinned = true,
  }) async {
    _check();
    calls.add('createNotice:$title:$content:$pinned');
    final created = Notice(
      id: 'n${noticeList.length + 1}',
      title: title,
      content: content,
      pinned: pinned,
      createdAt: DateTime.utc(2026, 12, 2),
      updatedAt: DateTime.utc(2026, 12, 2),
    );
    noticeList = [created, ...noticeList];
    return created;
  }

  @override
  Future<void> setNoticeImage(String id, Uint8List bytes) async {
    _check();
    calls.add('setNoticeImage:$id:${bytes.length}');
    _replace(id, (n) => '/api/v1/notices/$id/image?v=1');
  }

  @override
  Future<void> deleteNoticeImage(String id) async {
    _check();
    calls.add('deleteNoticeImage:$id');
    _replace(id, (n) => null);
  }

  void _replace(String id, String? Function(Notice) imageUrl) {
    noticeList = [
      for (final n in noticeList)
        n.id == id
            ? Notice(
                id: n.id,
                title: n.title,
                content: n.content,
                pinned: n.pinned,
                createdAt: n.createdAt,
                updatedAt: n.updatedAt,
                imageUrl: imageUrl(n),
              )
            : n,
    ];
  }

  @override
  Future<void> deleteNotice(String id) async {
    _check();
    calls.add('deleteNotice:$id');
    noticeList = noticeList.where((n) => n.id != id).toList();
  }

  @override
  Future<void> setNoticePinned(String id, bool pinned) async {
    _check();
    calls.add('setNoticePinned:$id:$pinned');
    noticeList = [
      for (final n in noticeList)
        n.id == id
            ? Notice(
                id: n.id,
                title: n.title,
                content: n.content,
                pinned: pinned,
                createdAt: n.createdAt,
                updatedAt: n.updatedAt,
                imageUrl: n.imageUrl,
              )
            : n,
    ];
  }

  @override
  Future<List<Inquiry>> inquiries() async {
    _check();
    return List.of(inquiryList);
  }

  @override
  Future<void> setInquiryStatus(String id, String status) async {
    _check();
    calls.add('inquiryStatus:$id:$status');
  }

  @override
  Future<List<StateChange>> history(String deviceId) async {
    _check();
    calls.add('history:$deviceId');
    return List.of(historyList);
  }

  @override
  Future<void> setAvailability(
    String deviceId, {
    required bool unavailable,
    String? reason,
  }) async {
    _check();
    calls.add('availability:$deviceId:$unavailable');
  }
}
