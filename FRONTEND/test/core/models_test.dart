import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/core/models.dart';
import 'package:jhy_flutter_app/core/time.dart';

void main() {
  test('/devices 실제 응답(demo-01)을 파싱한다', () {
    final d = DeviceStatus.fromJson({
      'device_id': 'demo-01',
      'device_name': '데모 건조기',
      'state': 'used',
      'available': false,
      'unavailable': false,
      'unavailable_reason': null,
      'sensor_error': null,
      'online': true,
      'communication_error': false,
      'last_updated_at': '2026-12-01T11:19:58.073290Z',
      'last_seen_at': '2026-12-01T11:19:58.073290Z',
      'subscriber_count': 0,
    });
    expect(d.deviceId, 'demo-01');
    expect(d.deviceName, '데모 건조기');
    expect(d.state, 'used');
    expect(d.available, false);
    expect(d.communicationError, false);
    expect(d.lastSeenAt!.isUtc, true);
    expect(d.subscriberCount, 0);
  });

  test('Z 없는 시각(/state/all)도 UTC로 읽는다', () {
    expect(
      parseUtc('2026-12-01T11:19:58.073290')!.isUtc,
      true,
    );
    expect(parseUtc(null), isNull);
  });

  test('UserProfile·Notice·Inquiry를 파싱한다', () {
    final u = UserProfile.fromJson({
      'user_id': 'u',
      'email': 'a@dsm.hs.kr',
      'name': '김',
      'number': '2416',
      'is_admin': false,
    });
    expect(u.number, '2416');
    final n = Notice.fromJson({
      'id': 'n1',
      'title': 't',
      'content': 'c',
      'pinned': true,
      'created_at': '2026-12-01T15:16:00Z',
      'updated_at': '2026-12-01T15:16:00Z',
    });
    expect(n.pinned, true);
    final i = Inquiry.fromJson({
      'id': 'i1',
      'device_id': null,
      'error_type': '고장',
      'title': '고장',
      'content': 'x',
      'status': 'unread',
      'created_at': '2026-12-01T15:16:00Z',
      'updated_at': '2026-12-01T15:16:00Z',
      'reporter': {'user_id': 'u', 'name': '김', 'number': '2416'},
    });
    expect(i.reporter!.name, '김');
    expect(i.deviceId, isNull);
  });

  test('kstLabel은 한국 시간으로 표시한다', () {
    expect(kstLabel(DateTime.utc(2026, 12, 1, 15, 16)), '26.12.02 00:16');
  });

  test('agoLabel은 경과 시간을 한국어로 표시한다', () {
    final now = DateTime.utc(2026, 12, 1, 15, 16);
    expect(agoLabel(DateTime.utc(2026, 12, 1, 15, 16), now), '방금 전');
    expect(agoLabel(DateTime.utc(2026, 12, 1, 14, 48), now), '28분 전');
    expect(agoLabel(DateTime.utc(2026, 12, 1, 12, 16), now), '3시간 전');
    expect(agoLabel(DateTime.utc(2026, 11, 29, 15, 16), now), '2일 전');
  });
}
