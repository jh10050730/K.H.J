import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/widgets.dart';
import 'package:jhy_flutter_app/app_theme.dart';
import 'package:jhy_flutter_app/core/api_client.dart';
import 'package:jhy_flutter_app/core/app_services.dart';
import 'package:jhy_flutter_app/core/models.dart';
import 'package:jhy_flutter_app/screens/admin_screens.dart';

import 'support/fake_admin.dart';
import 'support/fake_auth.dart';
import 'support/fake_repository.dart';
import 'support/test_app.dart';

void main() {
  Finder activeMachine(String label) => find.descendant(
    of: find.byKey(const Key('activeFloor1')),
    matching: find.text(label),
  );

  Future<void> openSettings(WidgetTester tester) async {
    await tester.tap(find.byTooltip('설정'));
    await tester.pumpAndSettle();
    expect(find.text('설정'), findsOneWidget);
  }

  Future<void> tapSettingsLink(WidgetTester tester, String label) async {
    final link = find.text(label);
    await tester.ensureVisible(link);
    await tester.pumpAndSettle();
    await tester.tap(link);
    await tester.pumpAndSettle();
  }

  Future<void> logIn(
    WidgetTester tester, {
    String email = 'kim@dsm.hs.kr',
    String password = 'password1',
  }) async {
    await tester.enterText(find.byKey(const Key('loginId')), email);
    await tester.enterText(find.byKey(const Key('loginPassword')), password);
    await tester.tap(find.byKey(const Key('loginButton')));
    await tester.pumpAndSettle();
  }

  testWidgets('로그인 비밀번호는 눈 버튼으로 보이거나 숨길 수 있다', (tester) async {
    final app = await openApp(tester, loggedOut: true);
    bool obscured() => tester
        .widget<EditableText>(
          find.descendant(
            of: find.byKey(const Key('loginPassword')),
            matching: find.byType(EditableText),
          ),
        )
        .obscureText;
    // 이메일 칸에는 눈 버튼이 없다.
    expect(find.byKey(const Key('loginPasswordEye')), findsOneWidget);
    expect(obscured(), isTrue);
    expect(find.byTooltip('비밀번호 보기'), findsOneWidget);

    await tester.tap(find.byKey(const Key('loginPasswordEye')));
    await tester.pump();
    expect(obscured(), isFalse);
    expect(find.byTooltip('비밀번호 숨기기'), findsOneWidget);

    await tester.tap(find.byKey(const Key('loginPasswordEye')));
    await tester.pump();
    expect(obscured(), isTrue);
    await closeApp(tester, app);
  });

  testWidgets('층 전환, 진행바 채움, 하단 바 크기와 로그아웃 영역', (tester) async {
    final app = await openApp(tester);
    expect(find.byKey(const Key('activeFloor1')), findsOneWidget);
    expect(find.byKey(const Key('floor1')), findsNothing);
    expect(find.byKey(const Key('floor2')), findsNothing);
    var rear = tester.getRect(find.byKey(const Key('rearFloor')));
    await tester.tapAt(Offset(rear.right - 10, rear.center.dy));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('activeFloor2')), findsOneWidget);
    // 처음엔 1층이 앞, 뒤(오른쪽) 판을 누르면 2층이 앞으로 온다. 모든 세탁실이 같다.
    expect(find.bySemanticsLabel('2층 (보는 중)'), findsOneWidget);
    expect(find.bySemanticsLabel('1층'), findsOneWidget);
    expect(find.byKey(const Key('machineDetailTitle')), findsNothing);
    rear = tester.getRect(find.byKey(const Key('rearFloor')));
    await tester.tapAt(Offset(rear.right - 10, rear.center.dy));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('activeFloor1')), findsOneWidget);
    await tester.tap(find.text('M4'));
    await tester.pumpAndSettle();
    final fill = tester.getSize(find.byKey(const Key('machineProgressFill')));
    expect(fill.height, greaterThan(0));
    expect(fill.width, greaterThan(0));
    final title = tester.getRect(find.byKey(const Key('machineDetailTitle')));
    final dot = tester.getRect(find.byKey(const Key('machineDetailStatusDot')));
    expect(dot.left, greaterThan(title.right));
    expect(
      tester
          .widget<Text>(find.byKey(const Key('machineDetailTitle')))
          .style
          ?.fontSize,
      48,
    );
    final progress = tester.getRect(
      find.byKey(const Key('machineProgressFill')),
    );
    final action = tester.getRect(find.byKey(const Key('machineAlertButton')));
    expect(action.top - progress.bottom, inExclusiveRange(0, 40));
    final homeNav = tester.getSize(find.bySemanticsLabel('마이페이지'));
    await tester.tap(find.byTooltip('상세 닫기'));
    await tester.tap(find.bySemanticsLabel('마이페이지'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.bySemanticsLabel('마이페이지')), homeNav);
    expect(find.text('프로필 설정'), findsNothing);
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -900),
    );
    await tester.pumpAndSettle();
    final logout = tester.getRect(find.byKey(const Key('logoutButton')));
    final nav = tester.getRect(find.bySemanticsLabel('마이페이지'));
    expect(logout.bottom, lessThan(nav.top));
    expect(tester.takeException(), isNull);
    await closeApp(tester, app);
  });

  group('로그인', () {
    testWidgets('쿠키가 없으면 로그인 화면이고, 로그인하면 건조기 현황으로 간다', (tester) async {
      final app = await openApp(tester, loggedOut: true);
      expect(find.textContaining('건조기가 끝나는 순간,'), findsOneWidget);
      expect(find.text('이메일'), findsOneWidget);

      await logIn(tester);
      expect(app.auth.calls, contains('login:kim@dsm.hs.kr'));
      expect(find.text('건조기 현황'), findsWidgets);
      expect(find.byKey(const Key('roomPager')), findsOneWidget);
      await closeApp(tester, app);
    });

    testWidgets('이미 로그인된 쿠키가 있으면 로그인 화면을 건너뛴다', (tester) async {
      final app = await openApp(tester);
      expect(find.textContaining('건조기가 끝나는 순간,'), findsNothing);
      expect(find.byKey(const Key('roomPager')), findsOneWidget);
      await closeApp(tester, app);
    });

    testWidgets('잘못된 비밀번호는 서버 메시지를 보여 주고 로그인 화면에 남는다', (tester) async {
      final auth = FakeAuthRepository()
        ..loginError = const ApiException(
          '아이디 또는 비밀번호가 올바르지 않습니다. 입력한 정보를 다시 확인해 주세요.',
          status: 401,
        );
      final app = await openApp(tester, auth: auth, loggedOut: true);
      await logIn(tester, password: 'wrong-pass');
      expect(
        find.text(keepWords('아이디 또는 비밀번호가 올바르지 않습니다. 입력한 정보를 다시 확인해 주세요.')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('roomPager')), findsNothing);
      await closeApp(tester, app);
    });

    testWidgets('빈 입력은 서버를 부르지 않고 안내한다', (tester) async {
      final app = await openApp(tester, loggedOut: true);
      await tester.tap(find.byKey(const Key('loginButton')));
      await tester.pumpAndSettle();
      expect(find.text('이메일을 입력해 주세요.'), findsOneWidget);
      expect(find.text('비밀번호를 입력해 주세요.'), findsOneWidget);
      expect(app.auth.calls, isNot(contains(startsWith('login'))));
      await closeApp(tester, app);
    });

    testWidgets('세션이 만료되면(401) 로그인 화면으로 돌아간다', (tester) async {
      final app = await openApp(tester);
      expect(find.byKey(const Key('roomPager')), findsOneWidget);
      app.services.session.expire();
      await tester.pumpAndSettle();
      expect(find.textContaining('건조기가 끝나는 순간,'), findsOneWidget);
      await closeApp(tester, app);
    });

    testWidgets('로그아웃하면 서버에 알리고 로그인 화면으로 간다', (tester) async {
      final app = await openApp(tester);
      await tester.tap(find.bySemanticsLabel('마이페이지'));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -900),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('logoutButton')));
      await tester.pumpAndSettle();
      expect(app.auth.calls, contains('logout'));
      expect(find.textContaining('건조기가 끝나는 순간,'), findsOneWidget);
      await closeApp(tester, app);
    });
  });

  group('건조기 현황', () {
    testWidgets('서버에서 받은 상태가 상세에 그대로 나온다', (tester) async {
      final app = await openApp(tester);

      await tester.tap(find.text('M1'));
      await tester.pumpAndSettle();
      expect(find.text('현재 상태 : 사용 중'), findsOneWidget);
      expect(find.text('알림 보내기'), findsOneWidget);
      expect(find.text('신고하기'), findsOneWidget);
      await tester.tap(find.byTooltip('상세 닫기'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('M2'));
      await tester.pumpAndSettle();
      expect(find.text('현재 상태 : 사용 가능'), findsOneWidget);
      expect(find.text('알림 보내기'), findsNothing);
      expect(
        tester.widget<Text>(find.byKey(const Key('machineProgressLabel'))).data,
        keepWords('사용 가능'),
      );
      await closeApp(tester, app);
    });

    testWidgets('서버에 없는 자리는 미연결이라 알림·신고를 못 한다', (tester) async {
      final app = await openApp(tester);
      await tester.tap(find.text('M3'));
      await tester.pumpAndSettle();
      expect(find.text('현재 상태 : 미연결'), findsOneWidget);
      expect(find.text(keepWords('아직 서버에 연결되지 않았어요')), findsOneWidget);
      expect(find.byKey(const Key('machineFavoriteButton')), findsNothing);
      final alert = tester.widget<FilledButton>(
        find.byKey(const Key('machineAlertButton')),
      );
      expect(alert.onPressed, isNull);
      final report = tester.widget<OutlinedButton>(
        find.byKey(const Key('machineReportButton')),
      );
      expect(report.onPressed, isNull);
      await closeApp(tester, app);
    });

    testWidgets('점검 중이거나 통신이 끊긴 건조기는 사용 가능으로 보이지 않는다', (tester) async {
      final repo = FakeRepository()
        ..deviceList = [
          device('demo-01', state: 'not_used', communicationError: true),
          device('dryer-02', state: 'unavailable', unavailable: true),
        ];
      final app = await openApp(tester, repo: repo);
      await tester.tap(find.text('M1'));
      await tester.pumpAndSettle();
      expect(find.text('현재 상태 : 통신 오류'), findsOneWidget);
      expect(find.text('알림 보내기'), findsNothing);
      await tester.tap(find.byTooltip('상세 닫기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('M2'));
      await tester.pumpAndSettle();
      expect(find.text('현재 상태 : 사용 불가'), findsOneWidget);
      await closeApp(tester, app);
    });

    testWidgets('상태 조회가 실패하면 안내 문구가 뜬다', (tester) async {
      final repo = FakeRepository()
        ..devicesError = const ApiException(
          '서버와 통신에 실패했어요. 인터넷 연결을 확인해 주세요.',
          network: true,
        );
      final app = await openApp(tester, repo: repo);
      expect(
        find.text(keepWords('서버와 통신에 실패했어요. 인터넷 연결을 확인해 주세요.')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await closeApp(tester, app);
    });

    testWidgets('알림을 신청하면 서버에 구독하고 배너가 뜬 뒤 해제할 수 있다', (tester) async {
      final app = await openApp(tester);
      await tester.tap(find.text('M1'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('machineAlertButton')));
      await tester.pumpAndSettle();
      expect(app.repo.subscribed, ['demo-01']);
      expect(find.text(keepWords('완료 알림을 신청했어요.')), findsOneWidget);
      expect(find.text('K.H.J 건조기 알림 · 지금'), findsOneWidget);
      expect(find.text('알림 설정 해제하기'), findsOneWidget);

      await tester.tap(find.byKey(const Key('machineAlertButton')));
      await tester.pumpAndSettle();
      expect(app.repo.unsubscribed, ['demo-01']);
      expect(find.text(keepWords('완료 알림을 해제했어요.')), findsOneWidget);
      expect(find.text('알림 보내기'), findsOneWidget);
      await closeApp(tester, app);
    });

    testWidgets('다른 사용자가 먼저 선택했으면(409) 서버 메시지를 보여 주고 상태는 그대로다', (tester) async {
      final repo = FakeRepository()
        ..deviceList = [device('demo-01')]
        ..subscribeError = const ApiException(
          '다른 사용자가 이미 이 건조기를 선택했습니다.',
          status: 409,
        );
      final app = await openApp(tester, repo: repo);
      await tester.tap(find.text('M1'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('machineAlertButton')));
      await tester.pumpAndSettle();
      expect(find.text('다른 사용자가 이미 이 건조기를 선택했습니다.'), findsOneWidget);
      expect(find.text('알림 보내기'), findsOneWidget);
      expect(find.text('완료 알림을 신청했어요.'), findsNothing);
      await closeApp(tester, app);
    });

    testWidgets('신청한 건조기가 끝나면 배너가 뜨고 알림 탭에 쌓인다', (tester) async {
      final app = await openApp(tester);
      await tester.tap(find.text('M1'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('machineAlertButton')));
      await tester.pumpAndSettle();

      app.repo.deviceList = [
        device('demo-01', state: 'completed', available: true),
        device('dryer-02', state: 'not_used', available: true),
      ];
      await app.state.refresh();
      await tester.pumpAndSettle();
      expect(find.text(keepWords('M-1 건조가 끝났어요')), findsOneWidget);
      expect(find.text('현재 상태 : 사용 가능'), findsOneWidget);
      expect(find.text('알림 보내기'), findsNothing);

      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('khjBanner')), findsNothing);

      await tester.tap(find.byTooltip('상세 닫기'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('공지 및 알림'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('알림').first);
      await tester.pumpAndSettle();
      expect(shown('M-1 건조가 끝났어요'), findsOneWidget);
      await closeApp(tester, app);
    });

    testWidgets('고장 신고는 문의로 접수된다', (tester) async {
      final app = await openApp(tester);
      await tester.tap(find.text('M1'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('machineReportButton')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('reportReasonField')),
        '작동이 멈췄어요',
      );
      await tester.pump();
      await tester.tap(find.text('다음'));
      await tester.pumpAndSettle();
      expect(app.repo.inquiries, isEmpty);
      await tester.tap(find.byKey(const Key('reportConfirmButton')));
      await tester.pumpAndSettle();
      expect(app.repo.inquiries.single['device_id'], 'demo-01');
      expect(find.text('고장 신고가 접수됐어요.'), findsOneWidget);
      expect(find.text('신고 완료'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await closeApp(tester, app);
    });

    testWidgets('즐겨찾기를 추가하면 서버에 저장되고 MY에 나온다', (tester) async {
      final app = await openApp(tester);
      await tester.tap(find.text('M1'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('machineFavoriteButton')));
      await tester.pumpAndSettle();
      expect(app.repo.favoriteAdded, ['demo-01']);
      await tester.tap(find.byTooltip('상세 닫기'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('마이페이지'));
      await tester.pumpAndSettle();
      expect(find.text('M - 1'), findsOneWidget);
      await closeApp(tester, app);
    });

    testWidgets('일반 사용자 세탁실 탭과 스와이프는 같은 배치로 이동한다', (tester) async {
      final app = await openApp(tester);

      // 1층에 보이는 건조기: 제1세탁실 M1~M4, 제2세탁실 M1~M5, 여자 세탁실 M2·M4·M6….
      expect(activeMachine('M4'), findsOneWidget);
      expect(activeMachine('M5'), findsNothing);

      await tester.drag(
        find.byKey(const Key('roomPager')),
        const Offset(-320, 0),
      );
      await tester.pumpAndSettle();
      expect(activeMachine('M5'), findsOneWidget);
      expect(activeMachine('M6'), findsNothing);

      await tester.tap(find.byKey(const Key('roomTab2')));
      await tester.pumpAndSettle();
      expect(activeMachine('M6'), findsOneWidget);
      expect(activeMachine('M5'), findsNothing);

      await tester.drag(
        find.byKey(const Key('roomPager')),
        const Offset(320, 0),
      );
      await tester.pumpAndSettle();
      expect(activeMachine('M5'), findsOneWidget);
      expect(activeMachine('M6'), findsNothing);
      await closeApp(tester, app);
    });
  });

  group('MY · 설정', () {
    testWidgets('작은 화면의 MY에 서버 통계와 현재 상태가 나오고 프로필을 열 수 있다', (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final inUse = device('demo-01');
      final available = device('dryer-02', state: 'not_used', available: true);
      final unavailable = device('dryer-24', unavailable: true);
      final repo = FakeRepository()
        ..deviceList = [inUse, available, unavailable]
        ..subscriptionList = [inUse]
        ..favoriteList = [available, unavailable]
        ..notificationList = [
          ServerNotification(
            id: 'n1',
            type: 'run_end',
            deviceId: available.deviceId,
            state: 'completed',
            title: '건조 완료',
            body: '',
            createdAt: DateTime.utc(2026, 12, 2),
          ),
        ];
      final app = await openApp(tester, repo: repo);

      await tester.tap(find.bySemanticsLabel('마이페이지'));
      await tester.pumpAndSettle();
      expect(shown('내 계정과 건조기 이용 현황을 확인해요.'), findsOneWidget);
      expect(find.text('1건'), findsOneWidget);
      expect(find.text('1대'), findsOneWidget);
      expect(find.text('2대'), findsOneWidget);
      expect(find.text('사용 중'), findsOneWidget);
      expect(find.text('사용 가능'), findsOneWidget);
      expect(find.text('사용 불가'), findsOneWidget);

      await tester.tap(find.text('kim@dsm.hs.kr'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('profileNickname')), findsOneWidget);
      await tester.tap(find.text('취소'));
      await tester.pumpAndSettle();
      final logout = find.byKey(const Key('logoutButton'));
      await tester.ensureVisible(logout);
      await tester.pumpAndSettle();
      expect(logout.hitTestable(), findsOneWidget);
      expect(
        tester.getRect(logout).bottom,
        lessThan(tester.getRect(find.bySemanticsLabel('마이페이지')).top),
      );
      await closeApp(tester, app);
    });

    testWidgets('프로필은 서버 값이고, 설정 변경은 기기에 저장된다', (tester) async {
      final repo = FakeRepository()
        ..deviceList = [device('demo-01')]
        ..favoriteList = [device('demo-01')];
      final app = await openApp(tester, repo: repo);

      await tester.tap(find.bySemanticsLabel('마이페이지'));
      await tester.pumpAndSettle();
      expect(find.text('김예준'), findsWidgets);
      expect(find.text('kim@dsm.hs.kr'), findsOneWidget);
      expect(find.text('M - 1'), findsOneWidget);

      await openSettings(tester);
      expect(find.text('3분으로 저장 · 재알림 미지원'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('reminderChip10')));
      await tester.tap(find.byKey(const Key('reminderChip10')));
      await tester.pumpAndSettle();
      expect(find.text('10분으로 저장 · 재알림 미지원'), findsOneWidget);
      expect(app.state.reminderMinutes, 10);
      await tester.tap(find.byTooltip('뒤로 가기'));
      await tester.pumpAndSettle();
      expect(find.text('MY'), findsOneWidget);
      await closeApp(tester, app);
    });

    testWidgets('작은 화면의 설정에서 스위치를 바꾸고 기타 항목까지 스크롤한다', (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final app = await openApp(tester);

      expect(find.byIcon(Icons.settings_outlined), findsOneWidget);
      expect(find.bySemanticsLabel('설정'), findsOneWidget);
      await openSettings(tester);
      expect(tester.widget<Text>(find.text('설정')).style?.fontSize, 32);
      expect(find.text('화면 모드'), findsOneWidget);
      expect(find.byTooltip('뒤로 가기'), findsOneWidget);

      final setting = find.bySemanticsLabel('앱 안 건조 완료 알림');
      expect(
        tester.getSemantics(setting).flagsCollection.isToggled.toBoolOrNull(),
        isTrue,
      );
      await tester.tap(setting);
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(setting).flagsCollection.isToggled.toBoolOrNull(),
        isFalse,
      );
      expect(app.state.completeNotifications, isFalse);

      for (final minutes in [5, 10, 3]) {
        final chip = find.byKey(Key('reminderChip$minutes'));
        await tester.ensureVisible(chip);
        await tester.tap(chip);
        await tester.pumpAndSettle();
        expect(app.state.reminderMinutes, minutes);
      }

      final version = find.byKey(const Key('appVersion'));
      await tester.ensureVisible(version);
      await tester.pumpAndSettle();
      expect(version.hitTestable(), findsOneWidget);
      expect(
        tester.getRect(version).bottom,
        lessThan(tester.getRect(find.byType(SingleChildScrollView)).bottom),
      );
      await tapSettingsLink(tester, '공지사항');
      expect(find.text('등록된 공지사항이 없어요.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await closeApp(tester, app);
    });
  });

  group('공지·문의·프로필', () {
    for (final page in ['문의하기', '프로필 설정']) {
      testWidgets('$page에서 설정으로 돌아온 뒤 로그아웃할 수 있다', (tester) async {
        final app = await openApp(tester);
        await openSettings(tester);
        await tapSettingsLink(tester, page);
        await tester.tap(find.byTooltip('뒤로 가기'));
        await tester.pumpAndSettle();
        expect(find.text('설정'), findsOneWidget);
        await tester.tap(find.byTooltip('뒤로 가기'));
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('마이페이지'));
        await tester.pumpAndSettle();
        final logoutButton = find.byKey(const Key('logoutButton'));
        await tester.ensureVisible(logoutButton);
        await tester.pumpAndSettle();
        await tester.tap(logoutButton);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('loginId')), findsOneWidget);
        await closeApp(tester, app);
      });
    }

    testWidgets('공지사항은 서버 목록이고 눌러서 본문을 볼 수 있다', (tester) async {
      final repo = FakeRepository()
        ..deviceList = [device('demo-01')]
        ..noticeList = [
          Notice(
            id: 'n1',
            title: '세탁실 이용 안내',
            content: '세탁물은 빨리 가져가 주세요.',
            pinned: true,
            createdAt: DateTime.utc(2026, 12, 1, 15),
            updatedAt: DateTime.utc(2026, 12, 1, 15),
          ),
        ];
      final app = await openApp(tester, repo: repo);
      await tester.tap(find.bySemanticsLabel('공지 및 알림'));
      await tester.pumpAndSettle();
      expect(shown('세탁실 이용 안내'), findsOneWidget);
      // 2026-12-01 15:00 UTC는 한국 시간으로 다음 날이다.
      expect(find.textContaining('26.12.02'), findsOneWidget);
      expect(find.text('황지후님 26.08.30  조회 13'), findsNothing);
      await tester.tap(shown('세탁실 이용 안내'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('noticeDetail')),
          matching: shown('세탁물은 빨리 가져가 주세요.'),
        ),
        findsOneWidget,
      );
      await closeApp(tester, app);
    });

    testWidgets('공지 조회가 실패하면 다시 불러올 수 있다', (tester) async {
      final repo = FakeRepository()
        ..deviceList = [device('demo-01')]
        ..noticesError = const ApiException('서버와 통신에 실패했어요.', network: true);
      final app = await openApp(tester, repo: repo);
      await tester.tap(find.bySemanticsLabel('공지 및 알림'));
      await tester.pumpAndSettle();
      expect(find.text('서버와 통신에 실패했어요.'), findsOneWidget);
      repo.noticesError = null;
      await tester.tap(find.byKey(const Key('retryNotices')));
      await tester.pumpAndSettle();
      expect(find.text('등록된 공지사항이 없어요.'), findsOneWidget);
      await closeApp(tester, app);
    });

    testWidgets('받은 알림이 없으면 빈 안내가 뜬다', (tester) async {
      final app = await openApp(tester);
      await tester.tap(find.bySemanticsLabel('공지 및 알림'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('알림').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('emptyAlerts')), findsOneWidget);
      expect(find.text('건조기가 전부 돌아갔습니다'), findsNothing);
      await closeApp(tester, app);
    });

    testWidgets('문의하기는 제목과 본문을 서버에 등록한다', (tester) async {
      final app = await openApp(tester);
      await openSettings(tester);
      await tapSettingsLink(tester, '문의하기');
      await tester.enterText(find.byKey(const Key('inquiryTitle')), '건조기 문의');
      await tester.enterText(
        find.byKey(const Key('inquiryBody')),
        'M-3 상태를 확인해주세요.',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('submitInquiry')));
      await tester.pumpAndSettle();
      expect(app.repo.inquiries.single['title'], '건조기 문의');
      expect(app.repo.inquiries.single['content'], 'M-3 상태를 확인해주세요.');
      expect(find.text('문의사항이 등록됐어요.'), findsOneWidget);
      await closeApp(tester, app);
    });

    testWidgets('프로필 이름을 바꾸면 서버에 저장되고 화면에 반영된다', (tester) async {
      final app = await openApp(tester);
      await openSettings(tester);
      await tapSettingsLink(tester, '프로필 설정');
      await tester.enterText(find.byKey(const Key('profileNickname')), '박새이');
      await tester.pump();
      await tester.tap(find.byKey(const Key('saveProfile')));
      await tester.pumpAndSettle();
      expect(app.auth.calls, contains('updateProfile:박새이:null'));
      expect(app.state.profileName, '박새이');
      await closeApp(tester, app);
    });
  });

  testWidgets('회원가입은 최신 Figma의 4단계 순서로 진행된다', (tester) async {
    final app = await openApp(tester, loggedOut: true);
    await tester.tap(find.byKey(const Key('openSignup')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('signupGrade')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1학년').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('signupClassroom')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1반').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('signupNumber')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1번').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('signupNext')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('signupName')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('signupName')), '황지후');
    await tester.pump();
    await tester.tap(find.byKey(const Key('signupGender_male')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('signupNext')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('signupPassword')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('signupPassword')), 'ttttt');
    await tester.enterText(
      find.byKey(const Key('signupPasswordConfirm')),
      'yyyg',
    );
    await tester.pumpAndSettle();
    expect(find.text(keepWords('비밀번호는 8자 이상 입력해 주세요.')), findsOneWidget);
    expect(find.text(keepWords('비밀번호가 일치하지 않습니다.')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('signupPassword')),
      'password1',
    );
    await tester.enterText(
      find.byKey(const Key('signupPasswordConfirm')),
      'password1',
    );
    await tester.pumpAndSettle();
    expect(find.text('비밀번호가 일치하지 않습니다.'), findsNothing);
    expect(find.text(keepWords('비밀번호 일치')), findsOneWidget);
    await tester.tap(find.byKey(const Key('signupNext')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('signupEmail')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('signupEmail')),
      'student@dsm.hs.kr',
    );
    await tester.pump();
    final sendCode = find.byKey(const Key('sendSignupCode'));
    await tester.tap(sendCode);
    await tester.pump();
    expect(find.text('30초'), findsOneWidget);
    expect(find.text(keepWords('인증번호를 보냈어요. 남은 시간 03:00')), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('29초'), findsOneWidget);
    expect(find.text(keepWords('인증번호를 보냈어요. 남은 시간 02:59')), findsOneWidget);

    // 30초가 지나면 유효 시간이 남아 있어도 재전송할 수 있다.
    await tester.pump(const Duration(seconds: 29));
    expect(find.text('재전송'), findsOneWidget);
    await tester.tap(sendCode);
    await tester.pump();
    expect(find.text('30초'), findsOneWidget);
    expect(find.text(keepWords('인증번호를 보냈어요. 남은 시간 03:00')), findsOneWidget);

    // 이메일을 고치면 이전 번호는 못 쓰니 바로 새로 보낼 수 있다.
    await tester.enterText(
      find.byKey(const Key('signupEmail')),
      'student2@dsm.hs.kr',
    );
    await tester.pump();
    expect(find.text('인증'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('signupEmail')),
      'student@dsm.hs.kr',
    );
    await tester.pump();
    await tester.tap(sendCode);
    await tester.pump();
    expect(find.text('30초'), findsOneWidget);

    // 3분이 지나면 만료 안내와 재전송 버튼이 나오고 다음으로 넘어갈 수 없다.
    await tester.pump(const Duration(minutes: 3));
    expect(find.text('재전송'), findsOneWidget);
    expect(find.text(keepWords('인증 시간이 만료됐어요. 다시 요청해 주세요.')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('signupCode')), '012345');
    await tester.pump();
    await tester.tap(find.byKey(const Key('signupNext')));
    await tester.pumpAndSettle();
    expect(find.text('가입이 완료됐어요'), findsNothing);

    await tester.tap(sendCode);
    await tester.pump();
    expect(find.text('30초'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('signupCode')), '012345');
    await tester.pump();
    await tester.tap(find.byKey(const Key('signupNext')));
    await tester.pumpAndSettle();
    // 가입해도 자동으로 로그인하지 않는다. 안내 후 로그인 화면으로 돌아가 직접 로그인한다.
    expect(find.text('가입이 완료됐어요'), findsOneWidget);
    expect(find.byKey(const Key('roomPager')), findsNothing);
    await tester.tap(find.byKey(const Key('signupGoLogin')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('loginButton')), findsOneWidget);
    expect(
      tester
          .widget<TextFormField>(find.byKey(const Key('loginId')))
          .controller!
          .text,
      'student@dsm.hs.kr',
    );
    expect(app.auth.calls, isNot(contains('login:student@dsm.hs.kr')));
    await tester.enterText(find.byKey(const Key('loginPassword')), 'password1');
    await tester.tap(find.byKey(const Key('loginButton')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('roomPager')), findsOneWidget);
    // 1학년 1반 1번 → 학번 1101, 이메일은 소문자로 서버에 보낸다.
    expect(app.auth.calls, [
      'me',
      // 처음, 30초 뒤 재전송, 이메일을 고쳤다 되돌린 뒤, 만료 뒤 재전송
      'sendSignupCode:student@dsm.hs.kr',
      'sendSignupCode:student@dsm.hs.kr',
      'sendSignupCode:student@dsm.hs.kr',
      'sendSignupCode:student@dsm.hs.kr',
      'verifySignupCode:student@dsm.hs.kr:012345',
      'signup:student@dsm.hs.kr:황지후:1101:male',
      'login:student@dsm.hs.kr',
      'me',
    ]);
    await closeApp(tester, app);
  });

  testWidgets('인증번호 발송이 실패하면 서버 메시지를 보여 주고 타이머는 시작하지 않는다', (tester) async {
    final auth = FakeAuthRepository()
      ..signupError = const ApiException('이미 가입된 이메일입니다.', status: 409);
    final app = await openApp(tester, auth: auth, loggedOut: true);
    await tester.tap(find.byKey(const Key('openSignup')));
    await tester.pumpAndSettle();
    for (final pick in [
      ['signupGrade', '1학년'],
      ['signupClassroom', '1반'],
      ['signupNumber', '1번'],
    ]) {
      await tester.tap(find.byKey(Key(pick[0])));
      await tester.pumpAndSettle();
      await tester.tap(find.text(pick[1]).last);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const Key('signupNext')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('signupName')), '황지후');
    await tester.pump();
    await tester.tap(find.byKey(const Key('signupGender_male')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('signupNext')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('signupPassword')),
      'password1',
    );
    await tester.enterText(
      find.byKey(const Key('signupPasswordConfirm')),
      'password1',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('signupNext')));
    await tester.pumpAndSettle();
    // 학교 이메일인지는 서버가 판단한다(관리자는 개인 이메일 허용). 거절 문구를 그대로 보여 준다.
    await tester.enterText(find.byKey(const Key('signupEmail')), 'a@gmail.com');
    await tester.pump();
    await tester.tap(find.byKey(const Key('sendSignupCode')));
    await tester.pumpAndSettle();
    expect(
      find.text(keepWords('학교 이메일(@dsm.hs.kr)로만 이용할 수 있습니다.')),
      findsOneWidget,
    );
    expect(app.auth.calls, contains('sendSignupCode:a@gmail.com'));

    await tester.enterText(find.byKey(const Key('signupEmail')), 'a@dsm.hs.kr');
    await tester.pump();
    await tester.tap(find.byKey(const Key('sendSignupCode')));
    await tester.pumpAndSettle();
    expect(find.text(keepWords('이미 가입된 이메일입니다.')), findsOneWidget);
    expect(find.text('03:00'), findsNothing);
    await closeApp(tester, app);
  });

  group('비밀번호', () {
    testWidgets('비밀번호 찾기는 학번·이름·이메일을 서버에 보내고 인증 후 새 비밀번호를 설정한다', (
      tester,
    ) async {
      final app = await openApp(tester, loggedOut: true);
      await tester.tap(find.textContaining('비밀번호를 잊으셨다면?'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('findGrade')), '2');
      await tester.enterText(find.byKey(const Key('findClassroom')), '4');
      await tester.enterText(find.byKey(const Key('findNumber')), '16');
      await tester.enterText(find.byKey(const Key('findName')), '김예준');
      await tester.enterText(
        find.byKey(const Key('findEmail')),
        'Kim@dsm.hs.kr',
      );
      await tester.pump();
      await tester.tap(find.text('인증 번호 발송'));
      await tester.pumpAndSettle();
      expect(app.auth.calls, contains('forgotPassword:kim@dsm.hs.kr:김예준:2416'));

      await tester.enterText(find.byKey(const Key('findCode')), '123456');
      await tester.pump();
      await tester.tap(find.text('비밀번호 변경'));
      await tester.pumpAndSettle();
      expect(app.auth.calls, contains('verifyForgotCode:kim@dsm.hs.kr:123456'));

      await tester.enterText(
        find.byKey(const Key('newPassword')),
        'newpass123',
      );
      await tester.enterText(
        find.byKey(const Key('newPasswordConfirm')),
        'newpass123',
      );
      await tester.pump();
      await tester.tap(find.text('변경하기'));
      await tester.pumpAndSettle();
      expect(app.auth.calls.last, 'changePassword');
      expect(find.textContaining('건조기가 끝나는 순간,'), findsOneWidget);
      await closeApp(tester, app);
    });

    testWidgets('서버가 계정을 못 찾으면 안내 시트가 뜬다', (tester) async {
      final auth = FakeAuthRepository()
        ..signupError = const ApiException('계정을 찾을 수 없습니다.', status: 404);
      final app = await openApp(tester, auth: auth, loggedOut: true);
      await tester.tap(find.textContaining('비밀번호를 잊으셨다면?'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('findGrade')), '2');
      await tester.enterText(find.byKey(const Key('findClassroom')), '4');
      await tester.enterText(find.byKey(const Key('findNumber')), '16');
      await tester.enterText(find.byKey(const Key('findName')), '김예준');
      await tester.enterText(
        find.byKey(const Key('findEmail')),
        'no@dsm.hs.kr',
      );
      await tester.pump();
      await tester.tap(find.text('인증 번호 발송'));
      await tester.pumpAndSettle();
      expect(find.text('인증번호 확인'), findsNothing);
      expect(find.byType(BackdropFilter), findsWidgets);
      await closeApp(tester, app);
    });
  });

  testWidgets('로고는 K.H.J이고 신고하기 버튼 문구는 영상과 같다', (tester) async {
    final app = await openApp(tester);
    expect(find.text('K.H.J'), findsWidgets);
    expect(find.text('J.H.Y'), findsNothing);
    await tester.tap(find.text('M1'));
    await tester.pumpAndSettle();
    expect(find.text('신고하기'), findsOneWidget);
    await closeApp(tester, app);
  });

  group('관리자', () {
    Future<TestApp> openAdmin(
      WidgetTester tester, {
      FakeAdminRepository? admin,
    }) => openApp(
      tester,
      auth: FakeAuthRepository(profile: testAdmin),
      admin: admin,
    );

    testWidgets('관리자 계정은 관리자 화면으로 들어가고 건조기 상태는 서버 값이다', (tester) async {
      final app = await openAdmin(tester);
      expect(find.text('건조기 현황'), findsWidgets);
      await tester.tap(find.text('M1'));
      await tester.pumpAndSettle();
      expect(find.text('건조기 ID : demo-01'), findsOneWidget);
      expect(find.text('이용 불가 설정'), findsOneWidget);
      expect(find.text('OOO님'), findsNothing);
      await closeApp(tester, app);
    });

    testWidgets('이용 불가 설정과 건조 로그는 서버로 간다', (tester) async {
      final admin = FakeAdminRepository()
        ..historyList = [
          StateChange(
            id: 1,
            state: 'used',
            createdAt: DateTime.utc(2026, 12, 1, 11, 19),
          ),
        ];
      final app = await openAdmin(tester, admin: admin);
      await tester.tap(find.text('M1'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('adminAvailabilityButton')));
      await tester.pumpAndSettle();
      expect(admin.calls, contains('availability:demo-01:true'));

      await tester.tap(find.byKey(const Key('adminMachineLogButton')));
      await tester.pumpAndSettle();
      expect(find.text('M - 1의 건조 로그'), findsOneWidget);
      expect(admin.calls, contains('history:demo-01'));
      expect(find.text('건조를 시작했어요'), findsOneWidget);
      expect(find.text('26.12.01 20:19'), findsOneWidget);
      await closeApp(tester, app);
    });

    testWidgets('서버에 없는 자리는 이용 불가 설정을 할 수 없다', (tester) async {
      final admin = FakeAdminRepository();
      final app = await openAdmin(tester, admin: admin);
      await tester.tap(find.text('M3'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('adminAvailabilityButton')));
      await tester.pumpAndSettle();
      expect(find.text('아직 서버에 연결되지 않은 건조기예요.'), findsOneWidget);
      expect(admin.calls, isEmpty);
      await closeApp(tester, app);
    });

    testWidgets('공지를 작성하면 서버에 등록되고 목록에 나온다', (tester) async {
      final admin = FakeAdminRepository();
      final app = await openAdmin(tester, admin: admin);
      await tester.tap(find.bySemanticsLabel('마이페이지'));
      await tester.pumpAndSettle();
      expect(find.text('관리자'), findsWidgets);
      expect(find.text('admin@dsm.hs.kr'), findsOneWidget);

      await tester.tap(find.text('공지사항 작성'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('adminNoticeTitle')),
        '새 공지사항',
      );
      await tester.enterText(
        find.byKey(const Key('adminNoticeBody')),
        '관리자가 작성한 공지 본문입니다.',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('adminSubmitNotice')));
      await tester.pumpAndSettle();
      expect(admin.calls, ['createNotice:새 공지사항:관리자가 작성한 공지 본문입니다.:true']);
      expect(find.byKey(const Key('adminNoticeTitle')), findsNothing);
      expect(find.text('새 공지사항'), findsOneWidget);
      await closeApp(tester, app);
    });

    testWidgets('공지 삭제 모드에서 휴지통을 누르면 서버에서 지운다', (tester) async {
      final admin = FakeAdminRepository()
        ..noticeList = [
          Notice(
            id: 'n9',
            title: '지울 공지',
            content: '본문',
            pinned: false,
            createdAt: DateTime.utc(2026, 12, 1),
            updatedAt: DateTime.utc(2026, 12, 1),
          ),
        ];
      final app = await openAdmin(tester, admin: admin);
      await tester.tap(find.bySemanticsLabel('마이페이지'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('공지사항 삭제'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('deleteNoticen9')));
      await tester.pumpAndSettle();
      // 되돌릴 수 없으므로 먼저 확인한다.
      expect(find.text('공지를 삭제할까요?'), findsOneWidget);
      expect(admin.calls, isEmpty);
      await tester.tap(find.byKey(const Key('adminConfirmDelete')));
      await tester.pumpAndSettle();
      expect(admin.calls, ['deleteNotice:n9']);
      expect(find.text('공지를 삭제했어요.'), findsOneWidget);
      expect(find.text('지울 공지'), findsNothing);
      await closeApp(tester, app);
    });

    testWidgets('문의 목록은 신고자와 함께 보이고 상태를 바꿀 수 있다', (tester) async {
      final admin = FakeAdminRepository()..inquiryList = [inquiry('i1')];
      final app = await openAdmin(tester, admin: admin);
      await tester.tap(find.bySemanticsLabel('마이페이지'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('문의사항 내역'));
      await tester.pumpAndSettle();
      expect(find.text('건조기가 고장 났어요'), findsOneWidget);
      expect(find.textContaining('김예준님'), findsOneWidget);
      await tester.tap(find.text('건조기가 고장 났어요'));
      await tester.pumpAndSettle();
      expect(find.text(keepWords('이상한 소리가 나요.')), findsOneWidget);
      await tester.tap(find.byKey(const Key('inquiryStatus_resolved')));
      await tester.pumpAndSettle();
      expect(admin.calls, ['inquiryStatus:i1:resolved']);
      // 서버 응답을 기다리지 않고 칩이 바로 바뀌고, 결과를 알려 준다.
      expect(
        tester
            .widget<ChoiceChip>(find.byKey(const Key('inquiryStatus_resolved')))
            .selected,
        isTrue,
      );
      expect(find.text("상태를 '해결됨'으로 바꿨어요."), findsOneWidget);
      await closeApp(tester, app);
    });

    testWidgets('목록을 불러오지 못하면 서버 메시지와 다시 불러오기가 뜬다', (tester) async {
      final admin = FakeAdminRepository()
        ..error = const ApiException('권한이 없습니다.', status: 403);
      final app = await openAdmin(tester, admin: admin);
      await tester.tap(find.bySemanticsLabel('공지 및 알림'));
      await tester.pumpAndSettle();
      expect(find.text(keepWords('권한이 없습니다.')), findsOneWidget);
      admin.error = null;
      await tester.tap(find.byKey(const Key('adminReload')));
      await tester.pumpAndSettle();
      expect(find.text('등록된 공지사항이 없어요.'), findsOneWidget);
      await closeApp(tester, app);
    });

    testWidgets('관리자도 로그아웃하면 로그인 화면으로 간다', (tester) async {
      final app = await openAdmin(tester);
      await tester.tap(find.bySemanticsLabel('마이페이지'));
      await tester.pumpAndSettle();
      // 테스트 화면(높이 600)은 짧아서 로그아웃 버튼이 아래 메뉴에 가린다. 스크롤해서 누른다.
      await tester.drag(find.text('MY'), const Offset(0, -300));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('adminLogoutButton')));
      await tester.pumpAndSettle();
      expect(app.auth.calls, contains('logout'));
      expect(find.textContaining('건조기가 끝나는 순간,'), findsOneWidget);
      await closeApp(tester, app);
    });

    testWidgets('오류 안내 창이 뜨고 버튼으로 닫힌다', (tester) async {
      final app = await makeApp();
      Widget shell(Key key, {bool lookup = false, bool server = false}) =>
          AppScope(
            services: app.services,
            child: MaterialApp(
              theme: buildJhyTheme(Brightness.dark),
              home: AdminShell(
                key: key,
                showLookupErrorOnStart: lookup,
                showErrorOnStart: server,
              ),
            ),
          );
      await tester.pumpWidget(shell(const ValueKey('a'), lookup: true));
      await tester.pumpAndSettle();
      expect(find.text(keepWords('건조기를 찾지 못했어요 (404)')), findsOneWidget);
      await tester.tap(find.byKey(const Key('adminLookupRetryButton')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('adminLookupRetryButton')), findsNothing);

      await tester.pumpWidget(shell(const ValueKey('b'), server: true));
      await tester.pumpAndSettle();
      // 201은 성공 코드라 오해를 부르므로 문구에서 뺐다.
      expect(find.text(keepWords('서버와 통신하지 못했어요')), findsOneWidget);
      await tester.tap(find.byKey(const Key('adminRetryButton')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('adminRetryButton')), findsNothing);
      await closeApp(tester, app);
    });
  });
}
