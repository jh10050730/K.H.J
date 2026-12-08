import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/core/api_client.dart';
import 'package:jhy_flutter_app/core/live_app_state.dart';
import 'package:jhy_flutter_app/core/models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_repository.dart';

const _ids = {'0:1': 'demo-01', '0:2': 'dryer-02'};
const _d1 = DryerRef(0, 1);
const _d2 = DryerRef(0, 2);
const _unlinked = DryerRef(1, 9);

class _DelayedPollingRepository extends FakeRepository {
  final pollInterval = Completer<int>();

  @override
  Future<int> pollSeconds() => pollInterval.future;
}

Future<(LiveAppState, FakeRepository, SharedPreferences)> _make({
  Map<String, Object> prefs = const {},
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final sp = await SharedPreferences.getInstance();
  final repo = FakeRepository()
    ..deviceList = [
      device('demo-01'),
      device('dryer-02', state: 'not_used', available: true),
    ];
  final state = LiveAppState(repo: repo, prefs: sp, deviceIds: _ids);
  return (state, repo, sp);
}

void main() {
  test('폴링을 중단하면 뒤늦게 주기를 받아도 조회하지 않는다', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final repo = _DelayedPollingRepository()..deviceList = [device('demo-01')];
    final state = LiveAppState(repo: repo, prefs: prefs, deviceIds: _ids);
    addTearDown(state.dispose);
    final start = state.startPolling();
    state.stopPolling();
    repo.pollInterval.complete(5);
    await start;
    expect(state.devices, isEmpty);
  });

  test('완료 알림이 꺼져도 푸시로 종료 상태와 구독을 정리한다', () async {
    final (state, repo, _) = await _make(
      prefs: {
        'completeNotifications': false,
        'subscribedIds': ['demo-01'],
      },
    );
    addTearDown(state.dispose);
    repo.deviceList = [device('demo-01', state: 'completed', available: true)];
    final refreshed = Completer<void>();
    state.addListener(() {
      if (!refreshed.isCompleted && state.statusOf(_d1)?.state == 'completed') {
        refreshed.complete();
      }
    });
    state.handlePush({
      'type': 'run_end',
      'device_id': 'demo-01',
      'state': 'completed',
    });
    await refreshed.future.timeout(const Duration(seconds: 2));
    expect(state.hasAlert(_d1), isFalse);
    expect(state.banner, isNull);
    expect(state.inbox, isEmpty);
  });

  group('viewOf', () {
    test('사용 중 / 사용 가능 / 대응표 밖은 미연결', () async {
      final (state, _, _) = await _make();
      await state.refresh();
      expect(state.viewOf(_d1), MachineView.using);
      expect(state.viewOf(_d2), MachineView.available);
      expect(state.viewOf(_unlinked), MachineView.unlinked);
    });

    test('서버에 없는 device_id는 미연결', () async {
      final (state, repo, _) = await _make();
      repo.deviceList = [device('demo-01')];
      await state.refresh();
      expect(state.viewOf(_d2), MachineView.unlinked);
    });

    test('통신 오류·점검·센서 오류는 사용 가능으로 보이지 않는다', () async {
      final (state, repo, _) = await _make();
      repo.deviceList = [
        device('demo-01', state: 'not_used', communicationError: true),
        device('dryer-02', state: 'unavailable', unavailable: true),
      ];
      await state.refresh();
      expect(state.viewOf(_d1), MachineView.commError);
      expect(state.viewOf(_d2), MachineView.unavailable);
    });
  });

  group('refresh', () {
    test('실패하면 loadError가 생기고 이전 상태는 유지, 성공하면 해제', () async {
      final (state, repo, _) = await _make();
      await state.refresh();
      repo.devicesError = const ApiException('서버와 통신에 실패했어요.', network: true);
      await state.refresh();
      expect(state.loadError, '서버와 통신에 실패했어요.');
      expect(state.viewOf(_d1), MachineView.using);
      repo.devicesError = null;
      await state.refresh();
      expect(state.loadError, isNull);
    });
  });

  group('알림 신청', () {
    test('신청하면 서버에 구독하고 저장하며 배너를 띄운다', () async {
      final (state, repo, sp) = await _make();
      await state.refresh();
      final error = await state.toggleAlert(_d1);
      expect(error, isNull);
      expect(repo.subscribed, ['demo-01']);
      expect(state.hasAlert(_d1), true);
      expect(sp.getStringList('subscribedIds'), ['demo-01']);
      expect(state.banner!.title, '완료 알림을 신청했어요.');
    });

    test('다시 누르면 해제한다', () async {
      final (state, repo, sp) = await _make();
      await state.refresh();
      await state.toggleAlert(_d1);
      await state.toggleAlert(_d1);
      expect(repo.unsubscribed, ['demo-01']);
      expect(state.hasAlert(_d1), false);
      expect(sp.getStringList('subscribedIds'), isEmpty);
    });

    test('409면 서버 메시지를 돌려주고 알림 상태는 그대로다', () async {
      final (state, repo, _) = await _make();
      await state.refresh();
      repo.subscribeError = const ApiException(
        '다른 사용자가 이미 이 건조기를 선택했습니다.',
        status: 409,
      );
      final error = await state.toggleAlert(_d1);
      expect(error, '다른 사용자가 이미 이 건조기를 선택했습니다.');
      expect(state.hasAlert(_d1), false);
      expect(state.banner, isNull);
    });

    test('미연결 자리는 서버를 부르지 않고 안내한다', () async {
      final (state, repo, _) = await _make();
      final error = await state.toggleAlert(_unlinked);
      expect(error, '아직 서버에 연결되지 않은 건조기예요.');
      expect(repo.subscribed, isEmpty);
    });

    test('가동이 끝나면(used→completed) 신청이 풀리고 알림함에 쌓인다', () async {
      final (state, repo, sp) = await _make();
      await state.refresh();
      await state.toggleAlert(_d1);
      repo.deviceList = [
        device('demo-01', state: 'completed', available: true),
        device('dryer-02', state: 'not_used', available: true),
      ];
      await state.refresh();
      expect(state.hasAlert(_d1), false);
      expect(sp.getStringList('subscribedIds'), isEmpty);
      expect(state.inbox.single.title, 'M-1 건조가 끝났어요');
      expect(state.banner!.title, 'M-1 건조가 끝났어요');
    });

    test('가동이 중단되면(used→stopped) 작동 중단 알림이 뜬다', () async {
      final (state, repo, _) = await _make();
      await state.refresh();
      await state.toggleAlert(_d1);
      repo.deviceList = [device('demo-01', state: 'stopped', available: true)];
      await state.refresh();
      expect(state.inbox.single.title, 'M-1 작동이 멈췄어요');
    });

    test('앱을 다시 켰을 때 이미 끝난 건조기의 옛 신청은 조용히 정리한다', () async {
      final (state, repo, sp) = await _make(
        prefs: {
          'subscribedIds': ['demo-01'],
        },
      );
      repo.deviceList = [
        device('demo-01', state: 'completed', available: true),
      ];
      expect(state.hasAlert(_d1), true);
      await state.refresh();
      expect(state.hasAlert(_d1), false);
      expect(sp.getStringList('subscribedIds'), isEmpty);
      expect(state.inbox, isEmpty);
      expect(state.banner, isNull);
    });
  });

  group('즐겨찾기', () {
    test('서버 목록을 대응표 자리로 바꾸고 표에 없는 건 제외한다', () async {
      final (state, repo, _) = await _make();
      repo.favoriteList = [device('dryer-02'), device('other-99')];
      await state.loadFavorites();
      expect(state.favorites, {_d2});
    });

    test('토글은 서버에 추가·삭제를 보낸다', () async {
      final (state, repo, _) = await _make();
      expect(await state.toggleFavorite(_d1), isNull);
      expect(repo.favoriteAdded, ['demo-01']);
      expect(state.isFavorite(_d1), true);
      await state.toggleFavorite(_d1);
      expect(repo.favoriteRemoved, ['demo-01']);
      expect(state.isFavorite(_d1), false);
    });
  });

  test('고장 신고는 문의로 접수된다', () async {
    final (state, repo, _) = await _make();
    expect(await state.report(_d1), isNull);
    expect(repo.inquiries.single['device_id'], 'demo-01');
    expect(repo.inquiries.single['error_type'], '고장');
    expect(state.isReported(_d1), true);
    expect(await state.report(_unlinked), '아직 서버에 연결되지 않은 건조기예요.');
  });

  test('설정은 저장되고 새 인스턴스에서 복원된다', () async {
    final (state, repo, sp) = await _make();
    state
      ..setVibration(false)
      ..setReminderMinutes(10)
      ..setCompleteNotifications(false)
      ..setQuietHours(false)
      ..setNotificationSound(true);
    final again = LiveAppState(repo: repo, prefs: sp, deviceIds: _ids);
    expect(again.vibration, false);
    expect(again.reminderMinutes, 10);
    expect(again.completeNotifications, false);
    expect(again.quietHours, false);
    expect(again.notificationSound, true);
  });

  test('알림함은 저장되어 다시 켜도 남는다', () async {
    final (state, repo, sp) = await _make();
    state.addPush(
      deviceId: 'demo-01',
      title: 'M-1 건조가 끝났어요',
      subtitle: '남자 세탁실 1',
    );
    final again = LiveAppState(repo: repo, prefs: sp, deviceIds: _ids);
    expect(again.inbox.single.title, 'M-1 건조가 끝났어요');
    expect(again.inbox.single.dryer, _d1);
  });

  test('이전 알림 저장본에는 ID가 없고 읽지 않은 상태로 복원된다', () {
    final notification = KhjNotification.fromJson({
      'kind': 'done',
      'title': '완료',
      'at': '2026-12-02T09:10:00.000Z',
    });
    expect(notification.id, isNull);
    expect(notification.read, isFalse);
  });

  group('푸시 수신', () {
    test('같은 건조기의 서로 다른 서버 ID를 보존하고 같은 ID는 무시한다', () async {
      final (state, repo, prefs) = await _make();
      addTearDown(state.dispose);
      void push(String id) => state.handlePush({
        'type': 'run_end',
        'device_id': 'demo-01',
        'state': 'completed',
        'notification_id': id,
      });

      push('n1');
      push('n2');
      push('n1');
      expect(state.inbox.map((n) => n.toJson()['id']), ['n2', 'n1']);
      final restored = LiveAppState(repo: repo, prefs: prefs, deviceIds: _ids);
      addTearDown(restored.dispose);
      expect(restored.inbox.map((n) => n.toJson()['id']), ['n2', 'n1']);
    });

    test('완료 푸시는 알림함에 쌓고 신청 표시를 지운다', () async {
      final (state, repo, _) = await _make();
      repo.deviceList = [device('demo-01')];
      await state.refresh();
      await state.toggleAlert(_d1);
      state.handlePush({
        'type': 'run_end',
        'device_id': 'demo-01',
        'state': 'completed',
      });
      expect(state.inbox.single.title, 'M-1 건조가 끝났어요');
      expect(state.inbox.single.kind, KhjNotificationKind.done);
      expect(state.hasAlert(_d1), false);
      state.dispose();
    });

    test('중단 푸시는 중단 문구로 쌓인다', () async {
      final (state, _, _) = await _make();
      state.handlePush({
        'type': 'run_end',
        'device_id': 'demo-01',
        'state': 'stopped',
      });
      expect(state.inbox.single.title, 'M-1 건조가 중단됐어요');
      expect(state.inbox.single.kind, KhjNotificationKind.stopped);
      state.dispose();
    });

    test('푸시 본문이 있으면 그 제목을 쓴다', () async {
      final (state, _, _) = await _make();
      state.handlePush(
        {'type': 'run_end', 'device_id': 'demo-01', 'state': 'completed'},
        title: '서버 제목',
        body: '서버 본문',
      );
      expect(state.inbox.single.title, '서버 제목');
      expect(state.inbox.single.subtitle, '서버 본문');
      state.dispose();
    });

    test('같은 건조기의 완료가 폴링과 푸시로 두 번 와도 한 번만 쌓인다', () async {
      final (state, repo, _) = await _make();
      repo.deviceList = [device('demo-01')];
      await state.refresh();
      await state.toggleAlert(_d1);
      repo.deviceList = [
        device('demo-01', state: 'completed', available: true),
      ];
      await state.refresh();
      expect(state.inbox, hasLength(1));
      state.handlePush({
        'type': 'run_end',
        'device_id': 'demo-01',
        'state': 'completed',
      });
      expect(state.inbox, hasLength(1));
      state.dispose();
    });

    test('알 수 없는 종류의 푸시는 무시한다', () async {
      final (state, _, _) = await _make();
      state.handlePush({'type': 'other'});
      state.handlePush({'type': 'run_end'});
      expect(state.inbox, isEmpty);
      state.dispose();
    });
  });

  group('서버 구독·알림 이력', () {
    test('서버 기록은 폴링 항목과 같은 ID의 푸시를 대체한다', () async {
      final (state, repo, _) = await _make();
      addTearDown(state.dispose);
      await state.refresh();
      await state.toggleAlert(_d1);
      repo.deviceList = [device('demo-01', state: 'completed')];
      await state.refresh();
      final polledAt = state.inbox.single.receivedAt;
      state.handlePush({
        'type': 'run_end',
        'device_id': 'demo-01',
        'state': 'completed',
        'notification_id': 'n1',
      });
      state.handlePush({
        'type': 'run_end',
        'device_id': 'dryer-02',
        'state': 'completed',
        'notification_id': 'n2',
      });
      repo.notificationList = [
        ServerNotification.fromJson({
          'id': 'n1',
          'type': 'run_end',
          'device_id': 'demo-01',
          'state': 'completed',
          'title': '서버 제목',
          'created_at': polledAt.toUtc().toIso8601String(),
          'read': true,
        }),
      ];

      await state.loadNotifications();
      expect(state.inbox.map((n) => n.id), unorderedEquals(['n1', 'n2']));
      final server = state.inbox.singleWhere((n) => n.title == '서버 제목');
      expect(server.read, isTrue);
    });

    test('개별 읽기는 즉시 표시하고 실패하면 되돌린다', () async {
      final (state, repo, prefs) = await _make();
      addTearDown(state.dispose);
      state.addPush(deviceId: 'demo-01', title: '완료', id: 'n1');
      repo.markNotificationsReadError = const ApiException('실패');

      final failed = state.markNotificationRead(state.inbox.single);
      expect(state.inbox.single.read, isTrue);
      expect(state.unreadCount, 0);
      await failed;
      expect(state.inbox.single.read, isFalse);
      expect(state.unreadCount, 1);

      repo.markNotificationsReadError = null;
      await state.markNotificationRead(state.inbox.single);
      expect(repo.notificationReadRequests, [
        ['n1'],
        ['n1'],
      ]);
      expect(state.receivedAlertCount, 1);
      final restored = LiveAppState(repo: repo, prefs: prefs, deviceIds: _ids);
      addTearDown(restored.dispose);
      expect(restored.inbox.single.read, isTrue);
    });

    test('전체 읽기는 ID 목록 없이 요청하고 모든 받은 알림을 읽는다', () async {
      final (state, repo, _) = await _make();
      addTearDown(state.dispose);
      state.addPush(deviceId: 'demo-01', title: '완료', id: 'n1');
      state.addPush(
        deviceId: 'dryer-02',
        title: '중단',
        kind: KhjNotificationKind.stopped,
      );
      expect(state.unreadCount, 2);

      final reading = state.markAllNotificationsRead();
      expect(state.unreadCount, 0);
      await reading;
      expect(repo.notificationReadRequests, [null]);
      expect(state.receivedAlertCount, 2);
    });

    test('로그인 데이터 불러오기는 서버 구독 목록으로 알림 신청을 덮어쓴다', () async {
      final (state, repo, sp) = await _make(
        prefs: {
          'subscribedIds': ['dryer-02'],
        },
      );
      addTearDown(state.dispose);
      repo.subscriptionList = [device('demo-01')];
      await state.loadAccount();
      expect(state.alerts, {_d1});
      expect(sp.getStringList('subscribedIds'), ['demo-01']);
    });

    test('알림 이력은 서버 기록으로 알림함을 채운다(최신순, 지도에 없는 기기도 표시)', () async {
      final (state, repo, _) = await _make();
      addTearDown(state.dispose);
      repo.notificationList = [
        ServerNotification(
          id: 'n2',
          type: 'run_end',
          deviceId: 'demo-01',
          state: 'stopped',
          title: '작동 중단',
          body: '멈췄어요',
          createdAt: DateTime.utc(2026, 12, 2, 9, 10),
        ),
        ServerNotification(
          id: 'n1',
          type: 'run_end',
          deviceId: 'unknown-9',
          state: 'completed',
          title: '건조 완료',
          body: '끝났어요',
          createdAt: DateTime.utc(2026, 12, 2, 8),
        ),
      ];
      await state.loadAccount();
      expect(state.inbox.map((n) => n.title), ['작동 중단', '건조 완료']);
      expect(state.inbox.first.kind, KhjNotificationKind.stopped);
      expect(state.inbox.first.dryer, _d1);
      expect(state.inbox.last.dryer, isNull);
      expect(state.receivedAlertCount, 2);
    });

    test('알림 이력 조회가 실패해도 기존 알림함은 남는다', () async {
      final (state, repo, _) = await _make();
      addTearDown(state.dispose);
      state.addPush(deviceId: 'demo-01', title: '로컬 알림');
      repo.notificationsError = const ApiException('실패');
      await state.loadAccount();
      expect(state.inbox.map((n) => n.title), ['로컬 알림']);
    });

    test('ServerNotification은 서버 JSON을 읽는다', () {
      final n = ServerNotification.fromJson({
        'id': 'x',
        'type': 'run_end',
        'device_id': 'demo-01',
        'state': 'completed',
        'title': '건조 완료',
        'body': '꺼내 주세요',
        'created_at': '2026-12-02T09:10:00.000000Z',
      });
      expect(n.createdAt, DateTime.utc(2026, 12, 2, 9, 10));
      expect(n.stopped, isFalse);
    });
  });
}
