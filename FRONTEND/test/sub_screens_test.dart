import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/app_theme.dart';
import 'package:jhy_flutter_app/core/live_app_state.dart';
import 'package:jhy_flutter_app/screens/auth_screens.dart';
import 'package:jhy_flutter_app/screens/main_shell.dart';
import 'package:jhy_flutter_app/screens/my_screens.dart';

import 'support/fake_repository.dart';
import 'support/test_app.dart';

Future<void> openSettingsPage(WidgetTester tester, String label) async {
  await tester.tap(find.byTooltip('설정'));
  await tester.pumpAndSettle();
  final link = find.text(label);
  await tester.ensureVisible(link);
  await tester.pumpAndSettle();
  await tester.tap(link);
  await tester.pumpAndSettle();
}

void main() {
  final back = find.byTooltip('뒤로 가기');
  final name = find.byKey(const Key('profileNickname'));
  final save = find.byKey(const Key('saveProfile'));
  final title = find.byKey(const Key('inquiryTitle'));
  final body = find.byKey(const Key('inquiryBody'));
  final send = find.byKey(const Key('submitInquiry'));

  testWidgets('프로필 사진 안내나 하단 탭 없이 뒤로 돌아간다', (tester) async {
    final app = await openApp(tester);
    await openSettingsPage(tester, '프로필 설정');

    final profile = find.byType(ProfileEditScreen);
    expect(profile, findsOneWidget);
    expect(find.textContaining('프로필 사진'), findsNothing);
    expect(find.byType(JhyBottomNav), findsNothing);
    expect(tester.getSize(back).shortestSide, greaterThanOrEqualTo(48));
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(profile, findsNothing);
    expect(find.byType(SettingsScreen), findsOneWidget);
    await closeApp(tester, app);
  });

  testWidgets('프로필 취소는 변경을 버리고 저장은 이름을 갱신한다', (tester) async {
    final app = await openApp(tester);
    final originalName = app.state.profileName;
    await openSettingsPage(tester, '프로필 설정');
    await tester.enterText(name, '취소할 이름');
    await tester.tap(find.widgetWithText(OutlinedButton, '취소'));
    await tester.pumpAndSettle();
    expect(find.byType(ProfileEditScreen), findsNothing);
    expect(app.state.profileName, originalName);
    expect(
      app.auth.calls.where((call) => call.startsWith('updateProfile:')),
      isEmpty,
    );

    final link = find.text('프로필 설정');
    await tester.ensureVisible(link);
    await tester.tap(link);
    await tester.pumpAndSettle();
    await tester.enterText(name, '  새 이름  ');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.byType(ProfileEditScreen), findsNothing);
    expect(app.state.profileName, '새 이름');
    expect(app.auth.calls, contains('updateProfile:새 이름:null'));
    await closeApp(tester, app);
  });

  testWidgets('프로필의 비밀번호 변경 행은 전용 화면을 연다', (tester) async {
    final app = await openApp(tester);
    await openSettingsPage(tester, '프로필 설정');
    await tester.tap(find.byKey(const Key('profilePassword')));
    await tester.pumpAndSettle();
    expect(find.byType(PasswordChangeScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ProfileEditScreen), findsOneWidget);
    await closeApp(tester, app);
  });

  testWidgets('문의하기는 하단 탭과 첨부 버튼 없이 필수 입력을 받는다', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(tester.view.resetViewInsets);
    final app = await openApp(tester);
    await openSettingsPage(tester, '문의하기');

    expect(find.byType(InquiryScreen), findsOneWidget);
    expect(find.byType(JhyBottomNav), findsNothing);
    expect(find.byKey(const Key('attachInquiryImage')), findsNothing);
    expect(tester.widget<FilledButton>(send).onPressed, isNull);
    await tester.enterText(title, ' 건조기 문의 ');
    await tester.enterText(body, '   ');
    await tester.pump();
    expect(tester.widget<FilledButton>(send).onPressed, isNull);
    await tester.enterText(body, ' 상태를 확인해 주세요. ');
    await tester.pump();
    expect(tester.widget<FilledButton>(send).onPressed, isNotNull);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    await tester.ensureVisible(send);
    await tester.pumpAndSettle();
    expect(send.hitTestable(), findsOneWidget);
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(app.repo.inquiries.single['title'], '건조기 문의');
    expect(app.repo.inquiries.single['content'], '상태를 확인해 주세요.');
    expect(find.byType(InquiryScreen), findsNothing);
    expect(find.byType(SettingsScreen), findsOneWidget);
    await closeApp(tester, app);
  });

  testWidgets('MY의 알림과 즐겨찾기 행은 선택한 건조기를 전달한다', (tester) async {
    final active = device('demo-01');
    final favorite = device('dryer-02', state: 'not_used', available: true);
    final repo = FakeRepository()
      ..deviceList = [active, favorite]
      ..subscriptionList = [active]
      ..favoriteList = [favorite];
    final app = await openApp(tester, repo: repo);
    final dryers = [app.state.alerts.single, app.state.favorites.single];
    final opened = <DryerRef>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildJhyTheme(Brightness.dark),
        home: Scaffold(
          body: MyScreen(
            openDrawer: () {},
            onLogout: () {},
            userState: app.state,
            onOpenDryer: opened.add,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final dryer in dryers) {
      final row = find.text(dryer.displayCode);
      await tester.ensureVisible(row);
      await tester.tap(row);
      await tester.pumpAndSettle();
    }
    expect(opened, dryers);
    await closeApp(tester, app);
  });
}
