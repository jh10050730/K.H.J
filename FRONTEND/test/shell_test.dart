import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/core/live_app_state.dart';
import 'package:jhy_flutter_app/screens/main_shell.dart';
import 'package:jhy_flutter_app/screens/my_screens.dart';

import 'support/test_app.dart';

void main() {
  final nav = find.byType(JhyBottomNav);
  final settings = find.byType(SettingsScreen);
  final gear = find.byIcon(Icons.settings_outlined).hitTestable();
  final back = find.byIcon(Icons.arrow_back_ios_new_rounded).hitTestable();

  testWidgets('홈 설정에서는 탭바를 숨기고 뒤로 가면 홈 탭으로 돌아온다', (tester) async {
    final app = await openApp(tester);
    try {
      expect(gear, findsOneWidget);
      await tester.tap(gear);
      await tester.pumpAndSettle();

      expect(nav, findsNothing);
      final settingsArea = tester.getRect(settings);
      final indicator = tester.getRect(find.byType(FigmaHomeIndicator));
      expect(settingsArea.bottom, indicator.bottom);
      expect(gear, findsNothing);
      expect(back, findsOneWidget);
      expect(find.byTooltip('뒤로 가기').hitTestable(), findsOneWidget);
      expect(find.bySemanticsLabel('뒤로 가기').hitTestable(), findsOneWidget);
      final backButton = find.ancestor(
        of: back,
        matching: find.byType(IconButton),
      );
      expect(tester.getSize(backButton), const Size(48, 48));

      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(tester.widget<JhyBottomNav>(nav).index, 1);
      expect(gear, findsOneWidget);
    } finally {
      await closeApp(tester, app);
    }
  });

  testWidgets('MY의 건조기 행에서 해당 세탁실과 상세 시트로 이동한다', (tester) async {
    final app = await openApp(tester);
    try {
      // 제2세탁실 M10은 2층(왼쪽 벽 9번 줄)이다.
      const dryers = [DryerRef(0, 1), DryerRef(1, 10)];
      final pager = find.byKey(const Key('roomPager'));
      final controller = tester.widget<PageView>(pager).controller!;
      app.state.favorites.addAll(dryers);
      for (final dryer in dryers) {
        if (dryer.room == 1) {
          await tester.tap(find.byTooltip('상세 닫기'));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('roomTab2')));
          await tester.pump();
          expect(controller.position.isScrollingNotifier.value, isTrue);
        }
        await tester.tap(find.bySemanticsLabel('마이페이지'));
        await tester.pump();
        final row = find.descendant(
          of: find.byType(MyScreen),
          matching: find.text(dryer.displayCode),
        );
        await tester.ensureVisible(row);
        await tester.tap(row);
        await tester.pumpAndSettle();

        expect(tester.widget<JhyBottomNav>(nav).index, 1);
        expect(controller.page, dryer.room);
        final detail = find.byKey(const Key('machineDetailTitle'));
        expect(tester.widget<Text>(detail).data, dryer.displayCode);
        final activeFloor = dryer.room == 0 ? 1 : 2;
        expect(find.byKey(ValueKey('activeFloor$activeFloor')), findsOneWidget);
      }
    } finally {
      await closeApp(tester, app);
    }
  });

  testWidgets('MY 설정에서 시스템 뒤로 가면 MY 탭으로 돌아온다', (tester) async {
    final app = await openApp(tester);
    try {
      await tester.tap(find.bySemanticsLabel('마이페이지'));
      await tester.pumpAndSettle();
      expect(gear, findsOneWidget);
      await tester.tap(gear);
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(tester.widget<JhyBottomNav>(nav).index, 2);
      expect(gear, findsOneWidget);
    } finally {
      await closeApp(tester, app);
    }
  });

  for (final bottomInset in [0.0, 56.0]) {
    testWidgets('360×640 화면에서 모든 탭의 바가 하단 영역 위에 있다 ($bottomInset)', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 640);
      tester.view.viewPadding = FakeViewPadding(bottom: bottomInset);
      addTearDown(tester.view.reset);
      final app = await openApp(tester);
      try {
        for (final (index, label) in [
          (0, '공지 및 알림'),
          (1, '건조기 현황'),
          (2, '마이페이지'),
        ]) {
          final tab = find.descendant(
            of: nav,
            matching: find.bySemanticsLabel(label),
          );
          await tester.tap(tab);
          await tester.pumpAndSettle();
          expect(tester.widget<JhyBottomNav>(nav).index, index);
          final bar = tester.getRect(nav);
          final indicator = tester.getRect(find.byType(FigmaHomeIndicator));
          expect(bar.height, 74);
          expect(bar.left, greaterThan(0));
          expect(bar.right, lessThan(360));
          expect(bar.top, greaterThan(0));
          expect(bar.bottom, lessThanOrEqualTo(indicator.top));
          expect(bar.bottom, lessThan(640 - bottomInset));
          expect(gear, findsOneWidget);
          expect(back, findsNothing);
          if (index == 1) {
            await tester.tap(find.text('M1'));
            await tester.pumpAndSettle();
            final action = tester.getRect(
              find.byKey(const Key('machineAlertButton')),
            );
            expect(action.bottom, lessThan(bar.top));
            await tester.tap(find.byTooltip('상세 닫기'));
            await tester.pumpAndSettle();
          }
          if (index == 2) {
            final scroll = find.descendant(
              of: find.byType(MyScreen),
              matching: find.byType(SingleChildScrollView),
            );
            expect(tester.getRect(scroll).bottom, 640);
            await tester.drag(scroll, const Offset(0, -900));
            await tester.pumpAndSettle();
            final logout = tester.getRect(
              find.byKey(const Key('logoutButton')),
            );
            expect(logout.bottom, lessThanOrEqualTo(bar.top - 16));
          }
        }
      } finally {
        await closeApp(tester, app);
      }
    });
  }
}
