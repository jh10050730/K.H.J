import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/core/models.dart';
import 'package:jhy_flutter_app/screens/auth_screens.dart';
import 'package:jhy_flutter_app/screens/main_shell.dart';
import 'package:jhy_flutter_app/screens/my_screens.dart';
import 'package:jhy_flutter_app/widgets.dart';

import 'support/fake_repository.dart';
import 'support/test_app.dart';

void main() {
  testWidgets('동작 줄이기에서는 탭, 설정, 상세와 페이지가 한 프레임에 바뀐다', (tester) async {
    final dispatcher = tester.binding.platformDispatcher;
    dispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
    final app = await openApp(tester);
    addTearDown(() => closeApp(tester, app));

    final machine = find.text('M1');
    final detail = find.byKey(const Key('machineDetailTitle'));
    await tester.tap(machine);
    await tester.pump();
    expect(detail, findsOneWidget);
    await tester.tap(find.byTooltip('상세 닫기'));
    await tester.pump();
    expect(detail, findsNothing);

    await tester.tap(find.bySemanticsLabel('마이페이지'));
    await tester.pump();
    final screen = find.byType(MyScreen);
    expect(screen, findsOneWidget);
    expect(tester.getTopLeft(screen).dy, 44);

    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pump();
    expect(find.byType(JhyBottomNav), findsNothing);
    await tester.tap(find.byTooltip('뒤로 가기'));
    await tester.pump();
    expect(find.byType(JhyBottomNav), findsOneWidget);

    await tester.tap(find.text(app.auth.profile.name));
    await tester.pump();
    expect(find.byType(ProfileEditScreen), findsOneWidget);
    expect(screen, findsNothing);
    Navigator.of(tester.element(find.byType(ProfileEditScreen))).pop();
    await tester.pump();
    expect(find.byType(ProfileEditScreen), findsNothing);
    expect(screen, findsOneWidget);

    await app.services.session.logout();
    await tester.pump();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(MainShell), findsNothing);
  });

  testWidgets('읽지 않은 알림이 남을 때만 하단 탭에 점이 보인다', (tester) async {
    final repo = FakeRepository()
      ..notificationList = [
        ServerNotification(
          id: 'n1',
          type: 'run_end',
          deviceId: 'demo-01',
          state: 'completed',
          title: '건조 완료',
          body: '',
          createdAt: DateTime.utc(2026, 12, 2, 9),
          read: false,
        ),
      ];
    final app = await openApp(tester, repo: repo);
    addTearDown(() => closeApp(tester, app));
    final dot = find.byKey(const Key('unreadNotificationDot'));
    expect(dot, findsOneWidget);
    await tester.tap(find.bySemanticsLabel('공지 및 알림'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('알림').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('모두 읽음'));
    await tester.pumpAndSettle();
    expect(dot, findsNothing);
  });

  testWidgets('PressableScale은 눌렀다 떼면 복귀하고 탭을 한 번만 전달한다', (tester) async {
    var taps = 0;
    const target = Key('pressableTarget');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: PressableScale(
              onTap: () => taps++,
              child: const SizedBox(key: target, width: 100, height: 48),
            ),
          ),
        ),
      ),
    );
    final scale = find.descendant(
      of: find.byType(PressableScale),
      matching: find.byType(ScaleTransition),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(target)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    expect(tester.widget<ScaleTransition>(scale).scale.value, .97);
    expect(taps, 0);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.widget<ScaleTransition>(scale).scale.value, 1);
    expect(taps, 1);

    final canceled = await tester.startGesture(
      tester.getCenter(find.byKey(target)),
    );
    await canceled.cancel();
    await tester.pumpAndSettle();
    expect(tester.widget<ScaleTransition>(scale).scale.value, 1);
    expect(taps, 1);
  });
}
