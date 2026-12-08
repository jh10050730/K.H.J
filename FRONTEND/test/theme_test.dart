import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/app_theme.dart';
import 'package:jhy_flutter_app/core/live_app_state.dart';
import 'package:jhy_flutter_app/screens/auth_screens.dart';
import 'package:jhy_flutter_app/screens/home_screen.dart';
import 'package:jhy_flutter_app/screens/my_screens.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_app.dart';

ThemeMode? _appMode(WidgetTester tester) =>
    tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode;

Color _appBackground(WidgetTester tester, Type screen) {
  final page = find.byType(screen);
  expect(page, findsOneWidget);
  final context = tester.element(page);
  final scaffold =
      context.findAncestorWidgetOfExactType<Scaffold>() ??
      tester.widget<Scaffold>(
        find.descendant(of: page, matching: find.byType(Scaffold)),
      );
  return scaffold.backgroundColor ?? Theme.of(context).scaffoldBackgroundColor;
}

SystemUiOverlayStyle _overlayStyle(WidgetTester tester) => tester
    .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
      find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first,
    )
    .value;

void main() {
  testWidgets('기본 화면 모드는 시스템 설정을 따른다', (tester) async {
    final dispatcher = tester.platformDispatcher;
    addTearDown(dispatcher.clearPlatformBrightnessTestValue);
    dispatcher.platformBrightnessTestValue = Brightness.dark;
    final app = await openApp(tester);
    expect(_appMode(tester), ThemeMode.system);
    expect(_appBackground(tester, HomeScreen), JhyPalette.dark.background);
    expect(_overlayStyle(tester).statusBarIconBrightness, Brightness.light);

    dispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    expect(_appBackground(tester, HomeScreen), JhyPalette.light.background);
    expect(_overlayStyle(tester).statusBarIconBrightness, Brightness.dark);
    await closeApp(tester, app);
  });

  testWidgets('좁은 화면에서도 화면 모드 세 버튼이 한 줄에 놓인다', (tester) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(320 * 2, 640 * 2);
    addTearDown(tester.view.reset);
    final app = await openApp(tester);
    await tester.tap(find.byTooltip('설정'));
    await tester.pumpAndSettle();
    final tops = [
      for (final mode in ThemeMode.values)
        tester.getRect(find.byKey(Key('themeMode_${mode.name}'))).top,
    ];
    expect(tops.toSet(), hasLength(1));
    expect(tester.takeException(), isNull);
    await closeApp(tester, app);
  });

  testWidgets('라이트 선택을 저장하고 앱 재시작 및 로그아웃 이후에도 유지한다', (tester) async {
    final app = await openApp(tester);
    await tester.tap(find.byTooltip('설정'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('themeMode_system')), findsOneWidget);
    final darkChip = find.byKey(const Key('themeMode_dark'));
    await tester.tap(darkChip);
    await tester.pumpAndSettle();
    expect(_appMode(tester), ThemeMode.dark);
    expect(_appBackground(tester, SettingsScreen), JhyPalette.dark.background);
    final lightChip = find.byKey(const Key('themeMode_light'));
    expect(lightChip, findsOneWidget);
    await tester.tap(lightChip);
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(_appMode(tester), ThemeMode.light);
    expect(prefs.getString('themeMode'), 'light');

    final restarted = LiveAppState(repo: app.repo, prefs: prefs);
    addTearDown(restarted.dispose);
    expect(restarted.themeMode, ThemeMode.light);

    await app.services.session.logout();
    await tester.pumpAndSettle();
    expect(find.text('로그인'), findsWidgets);
    expect(_appMode(tester), ThemeMode.light);
    expect(prefs.getString('themeMode'), 'light');
    await closeApp(tester, app);
  });

  testWidgets('라이트 홈, MY, 설정, 로그인 화면은 라이트 배경을 사용한다', (tester) async {
    final app = await openApp(tester);
    await tester.tap(find.byTooltip('설정'));
    await tester.pumpAndSettle();
    final lightChip = find.byKey(const Key('themeMode_light'));
    expect(lightChip, findsOneWidget);
    await tester.tap(lightChip);
    await tester.pumpAndSettle();
    expect(_appBackground(tester, SettingsScreen), JhyPalette.light.background);

    await tester.tap(find.byTooltip('뒤로 가기'));
    await tester.pumpAndSettle();
    expect(_appBackground(tester, HomeScreen), JhyPalette.light.background);

    await tester.tap(find.bySemanticsLabel('마이페이지'));
    await tester.pumpAndSettle();
    expect(_appBackground(tester, MyScreen), JhyPalette.light.background);

    await app.services.session.logout();
    await tester.pumpAndSettle();
    expect(_appBackground(tester, LoginScreen), JhyPalette.light.background);
    await closeApp(tester, app);
  });
}
