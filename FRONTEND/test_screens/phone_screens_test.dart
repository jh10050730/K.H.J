// 여러 폰 크기에서 주요 화면을 실제 글꼴로 그려 PNG로 남긴다(GitHub Actions의 frontend 워크플로).
// 실행: flutter test test_screens --update-goldens  → test_screens/out/*.png
// 일반 테스트(flutter test)에는 들지 않는다. 화면이 넘치면(overflow) 실패한다.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/core/models.dart';

import '../test/support/fake_auth.dart';
import '../test/support/fake_repository.dart';
import '../test/support/test_app.dart';

/// 이름 → (논리 폭, 논리 높이, 기기 픽셀 비율, 위·아래 시스템 여백).
const phones = <String, (double, double, double, double, double)>{
  'galaxy_s25': (384, 832, 2.8125, 32, 24),
  'galaxy_s25_ultra': (412, 891, 3.5, 32, 24),
  'pixel_8': (412, 915, 2.625, 32, 24),
  'small_360x640': (360, 640, 2, 24, 0),
  'fold_cover_344x882': (344, 882, 2.625, 32, 24),
  'tablet_800x1280': (800, 1280, 2, 24, 24),
  // 아이폰: 다이내믹 아일랜드(위)와 홈 표시줄(아래) 여백까지 실제 기기 값으로.
  'iphone_16': (393, 852, 3, 59, 34),
  'iphone_16_pro_max': (440, 956, 3, 62, 34),
  'iphone_se': (375, 667, 2, 20, 0),
};

Future<void> _loadFont(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final file in files) {
    final bytes = File(file).readAsBytesSync();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
}

void main() {
  setUpAll(() async {
    await _loadFont('Pretendard', [
      'assets/fonts/Pretendard-Medium.otf',
      'assets/fonts/Pretendard-Bold.otf',
    ]);
    await _loadFont('NotoSansKR', ['assets/fonts/NotoSansKR-Bold.otf']);
    // 기본 글꼴(Roboto) 자리에도 한글이 나오도록 앱 글꼴을 넣는다(폰은 시스템 글꼴로 대신 그린다).
    await _loadFont('Roboto', ['assets/fonts/Pretendard-Medium.otf']);
    // 워크플로가 Flutter SDK의 아이콘 글꼴을 이 폴더에 복사해 둔다.
    final icons = File('test_screens/materialicons-regular.otf');
    if (icons.existsSync()) await _loadFont('MaterialIcons', [icons.path]);
  });

  for (final MapEntry(key: name, value: (w, h, dpr, top, bottom))
      in phones.entries) {
    Future<TestApp> open(
      WidgetTester tester, {
      bool loggedOut = false,
      bool admin = false,
    }) async {
      tester.view.devicePixelRatio = dpr;
      tester.view.physicalSize = Size(w * dpr, h * dpr);
      tester.view.padding = FakeViewPadding(
        top: top * dpr,
        bottom: bottom * dpr,
      );
      addTearDown(tester.view.reset);
      final now = DateTime.now().toUtc();
      final repo = FakeRepository()
        ..notificationList = [
          for (final (id, ago, state, title, body, read) in [
            ('a1', 12, 'completed', '2번 건조기 건조가 끝났어요', '세탁물을 찾아가 주세요.', false),
            ('a2', 95, 'stopped', '5번 건조기 건조가 중단됐어요', '문이 열려 멈췄어요.', false),
            ('a3', 60 * 26, 'completed', '1번 건조기 건조가 끝났어요', '', true),
          ])
            ServerNotification(
              id: id,
              type: 'run_end',
              deviceId: 'demo-01',
              state: state,
              title: title,
              body: body,
              createdAt: now.subtract(Duration(minutes: ago)),
              read: read,
            ),
        ]
        ..noticeList = [
          Notice(
            id: 'n1',
            title: 'K.H.J 건조기 앱에 오신 것을 환영합니다',
            content: '건조기 현황을 실시간으로 확인하세요.',
            pinned: true,
            createdAt: DateTime.utc(2026, 12, 1),
            updatedAt: DateTime.utc(2026, 12, 1),
          ),
          Notice(
            id: 'n2',
            title: '세탁실 점검 안내',
            content:
                '12월 10일 오전에 세탁실 건조기를 점검합니다.\n\n'
                '점검 시간: 오전 9시 ~ 12시\n'
                '대상: 남자 세탁실 1층, 2층 건조기 전체\n\n'
                '점검 중에는 건조기를 쓸 수 없어요. 미리 세탁물을 찾아가 주세요.',
            pinned: false,
            createdAt: DateTime.utc(2026, 11, 28),
            updatedAt: DateTime.utc(2026, 11, 28),
          ),
        ];
      final app = await openApp(
        tester,
        repo: repo,
        loggedOut: loggedOut,
        auth: admin ? FakeAuthRepository(profile: testAdmin) : null,
      );
      await app.state.setThemeMode(ThemeMode.light);
      await tester.pumpAndSettle();
      return app;
    }

    Future<void> shot(WidgetTester tester, String screen) async {
      expect(tester.takeException(), isNull, reason: '$name $screen');
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('out/${name}_$screen.png'),
      );
    }

    testWidgets('$name 로그인·회원가입', (tester) async {
      final app = await open(tester, loggedOut: true);
      await shot(tester, '1_login');
      await tester.tap(find.byKey(const Key('openSignup')));
      await tester.pumpAndSettle();
      await shot(tester, '2_signup');
      await closeApp(tester, app);
    });

    for (final dark in [false, true]) {
      final mode = dark ? '_dark' : '';
      testWidgets('$name 사용자 화면${dark ? ' (다크)' : ''}', (tester) async {
        final app = await open(tester);
        if (dark) {
          await app.state.setThemeMode(ThemeMode.dark);
          await tester.pumpAndSettle();
        }
        await shot(tester, '3_home$mode');
        await tester.tap(find.bySemanticsLabel('공지 및 알림'));
        await tester.pumpAndSettle();
        await shot(tester, '4_notice$mode');
        await tester.tap(shown('세탁실 점검 안내'));
        await tester.pumpAndSettle();
        await shot(tester, '4b_notice_detail$mode');
        await tester.tap(find.byTooltip('뒤로 가기'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('알림').first);
        await tester.pumpAndSettle();
        await shot(tester, '4c_alerts$mode');
        await tester.tap(find.bySemanticsLabel('마이페이지'));
        await tester.pumpAndSettle();
        await shot(tester, '5_my$mode');
        await closeApp(tester, app);
      });
    }

    testWidgets('$name 그 밖의 화면', (tester) async {
      Future<void> back() async {
        tester.state<NavigatorState>(find.byType(Navigator).first).pop();
        await tester.pumpAndSettle();
      }

      Future<void> settingsLink(String label) async {
        final link = find.text(label);
        await tester.ensureVisible(link);
        await tester.pumpAndSettle();
        await tester.tap(link);
        await tester.pumpAndSettle();
      }

      final app = await open(tester);
      await tester.tap(find.text('M1'));
      await tester.pumpAndSettle();
      await shot(tester, '8_machine_detail');
      // 시트 바깥(어두운 막)을 눌러 시트를 닫는다.
      final sheet = tester.getRect(
        find.ancestor(
          of: find.byKey(const Key('machineDetailTitle')),
          matching: find.byType(BackdropFilter),
        ),
      );
      await tester.tapAt(Offset(sheet.center.dx, sheet.top - 12));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('설정'));
      await tester.pumpAndSettle();
      await shot(tester, '9_settings');
      await settingsLink('프로필 설정');
      await shot(tester, '9b_profile');
      await tester.tap(find.byKey(const Key('profilePassword')));
      await tester.pumpAndSettle();
      await shot(tester, '9c_password');
      await back();
      await back();
      await settingsLink('문의하기');
      await shot(tester, '9d_inquiry');
      await closeApp(tester, app);
    });

    testWidgets('$name 비밀번호 찾기', (tester) async {
      final app = await open(tester, loggedOut: true);
      await tester.tap(find.textContaining('비밀번호 찾기', findRichText: true));
      await tester.pumpAndSettle();
      await shot(tester, '1b_forgot');
      await closeApp(tester, app);
    });

    testWidgets('$name 관리자 화면', (tester) async {
      final app = await open(tester, admin: true);
      await shot(tester, '6_admin_home');
      await tester.tap(find.bySemanticsLabel('공지 및 알림'));
      await tester.pumpAndSettle();
      await shot(tester, '7_admin_notice');
      await closeApp(tester, app);
    });
  }
}
