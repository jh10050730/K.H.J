import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/core/admin_repository.dart';
import 'package:jhy_flutter_app/core/api_client.dart';

import '../support/fake_auth.dart';

void main() {
  late FakeAdapter adapter;
  late ApiAdminRepository repo;

  ApiAdminRepository build(FakeAdapter a) {
    final dio = Dio(
      BaseOptions(baseUrl: 'https://x.test', validateStatus: (_) => true),
    )..httpClientAdapter = a;
    return ApiAdminRepository(ApiClient(dio: dio, baseUrl: 'https://x.test'));
  }

  test('공지 작성·삭제는 관리자 경로로 보낸다', () async {
    adapter = FakeAdapter((o) => jsonBody({'ok': true}));
    repo = build(adapter);
    await repo.createNotice(title: '제목', content: '본문', pinned: true);
    await repo.deleteNotice('n 1');
    expect(adapter.requests[0].method, 'POST');
    expect(adapter.requests[0].path, '/api/v1/admin/notices');
    expect(adapter.requests[0].data, {
      'title': '제목',
      'content': '본문',
      'pinned': true,
    });
    expect(adapter.requests[1].method, 'DELETE');
    expect(adapter.requests[1].path, '/api/v1/admin/notices/n%201');
  });

  test('이용 불가 설정은 reason을 비우면 보내지 않는다', () async {
    adapter = FakeAdapter((o) => jsonBody({'ok': true}));
    repo = build(adapter);
    await repo.setAvailability('demo-01', unavailable: true);
    await repo.setAvailability('demo-01', unavailable: false, reason: '점검');
    expect(
      adapter.requests[0].path,
      '/api/v1/admin/devices/demo-01/availability',
    );
    expect(adapter.requests[0].data, {'unavailable': true});
    expect(adapter.requests[1].data, {'unavailable': false, 'reason': '점검'});
  });

  test('상태 이력과 문의 목록을 모델로 읽는다', () async {
    adapter = FakeAdapter((o) {
      if (o.path.endsWith('/history')) {
        return jsonBody({
          'state_changes': [
            {
              'id': 1,
              'state': 'used',
              'created_at': '2026-12-01T11:19:58Z',
              'unavailable_reason': null,
            },
          ],
        });
      }
      return jsonBody([
        {
          'id': 'i1',
          'device_id': null,
          'error_type': '문의',
          'title': 't',
          'content': 'c',
          'status': 'unread',
          'created_at': '2026-12-01T11:19:58Z',
          'updated_at': '2026-12-01T11:19:58Z',
          'reporter': null,
        },
      ]);
    });
    repo = build(adapter);
    final history = await repo.history('demo-01');
    expect(history.single.state, 'used');
    final inquiries = await repo.inquiries();
    expect(inquiries.single.reporter, isNull);
    await repo.setInquiryStatus('i1', 'resolved');
    expect(adapter.requests.last.path, '/api/v1/admin/inquiries/i1/status');
    expect(adapter.requests.last.data, {'status': 'resolved'});
  });

  test('응답 모양이 다르면 ApiException으로 알린다(무한 로딩·빈 목록 방지)', () async {
    adapter = FakeAdapter((o) => jsonBody({'unexpected': true}));
    repo = build(adapter);
    await expectLater(repo.history('demo-01'), throwsA(isA<ApiException>()));
    adapter = FakeAdapter((o) => jsonBody([1, 2]));
    repo = build(adapter);
    await expectLater(repo.notices(), throwsA(isA<ApiException>()));
    await expectLater(repo.inquiries(), throwsA(isA<ApiException>()));
  });
}
