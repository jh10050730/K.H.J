import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/screens/auth_screens.dart';
import 'package:jhy_flutter_app/widgets.dart';

import 'support/fake_auth.dart';
import 'support/test_app.dart';

/// 여러 폰 크기(논리 픽셀). 갤럭시 S25는 384×832로 에뮬레이터(411×914)보다 좁다.
const phones = <String, Size>{
  '갤럭시 S25': Size(384, 832),
  '갤럭시 S25 울트라': Size(412, 891),
  '픽셀 8': Size(412, 915),
  '작은 폰(360×640)': Size(360, 640),
  '아이폰 SE급(375×667)': Size(375, 667),
  '폴드 접힘(344×882)': Size(344, 882),
  '태블릿(800×1280)': Size(800, 1280),
};

Future<void> setPhone(WidgetTester tester, Size size) async {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = size * 3;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('메일에서 복사한 인증번호의 공백·줄바꿈은 지우고 숫자만 남긴다', (tester) async {
    final controller = TextEditingController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TextField(
            controller: controller,
            inputFormatters: codeInputFormatters,
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), ' 1 2 3 4 5 6 \n');
    expect(controller.text, '123456');
    await tester.enterText(find.byType(TextField), '1234567');
    expect(controller.text, '123456');
  });

  testWidgets('관리자 로그인 인증번호 칸도 붙여 넣은 공백을 지운다', (tester) async {
    final auth = FakeAuthRepository(profile: testAdmin)
      ..requireLoginCode = true;
    final app = await openApp(tester, auth: auth, loggedOut: true);
    await tester.enterText(find.byKey(const Key('loginId')), testAdmin.email);
    await tester.enterText(find.byKey(const Key('loginPassword')), 'password1');
    await tester.tap(find.byKey(const Key('loginButton')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('loginCodeEmail1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('loginCodeSend')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('loginCode')), '1 2 3 4 5 6 ');
    await tester.tap(find.byKey(const Key('loginCodeSubmit')));
    await tester.pumpAndSettle();
    expect(auth.calls, contains('verifyLoginCode:${testAdmin.email}:123456'));
    await closeApp(tester, app);
  });

  testWidgets('안드로이드 3버튼 내비게이션 바가 있어도 하단 버튼이 가려지지 않는다', (tester) async {
    const size = Size(411, 914);
    const navBar = 48.0;
    await setPhone(tester, size);
    tester.view.viewPadding = const FakeViewPadding(bottom: navBar * 3);
    tester.view.padding = const FakeViewPadding(bottom: navBar * 3);
    final app = await openApp(tester, loggedOut: true);
    for (final key in ['loginButton', 'openSignup']) {
      expect(
        tester.getRect(find.byKey(Key(key))).bottom,
        lessThanOrEqualTo(size.height - navBar),
        reason: key,
      );
    }
    await tester.tap(find.byKey(const Key('openSignup')));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.byKey(const Key('signupNext'))).bottom,
      lessThanOrEqualTo(size.height - navBar),
    );
    await closeApp(tester, app);
  });

  for (final MapEntry(key: name, value: size) in phones.entries) {
    testWidgets('$name: 로그인 화면이 폭에 꼭 맞고 넘치지 않는다', (tester) async {
      await setPhone(tester, size);
      final app = await openApp(tester, loggedOut: true);
      expect(tester.takeException(), isNull);
      final (scale, _) = DesignCanvas.layout(size, minHeight: 852);
      final button = tester.getRect(find.byKey(const Key('loginButton')));
      // 디자인의 로그인 버튼(폭 349, 왼쪽 22)이 폰 폭에 비례해 놓인다.
      expect(button.width, closeTo(349 * scale, 1.5));
      final left = (size.width - DesignCanvas.width * scale) / 2;
      expect(button.left, closeTo(left + 22 * scale, 1.5));
      // 버튼이 화면 안에 있다(짧은 화면은 전체를 줄여 담는다).
      expect(button.right, lessThanOrEqualTo(size.width));
      expect(button.bottom, lessThanOrEqualTo(size.height));
      await closeApp(tester, app);
    });

    testWidgets('$name: 홈 화면 제목이 폭에 맞게 놓이고 넘치지 않는다', (tester) async {
      await setPhone(tester, size);
      final app = await openApp(tester);
      expect(tester.takeException(), isNull);
      final title = tester.getRect(find.text('건조기 현황'));
      expect(title.left, greaterThan(0));
      expect(title.right, lessThan(size.width));
      if (size.width <= 430) {
        // 폰에서는 양옆 여백 없이 꽉 찬다: 제목 왼쪽 16 단위가 폭에 비례한다.
        final scale = DesignCanvas.scaleFor(size.width);
        if (size.height / scale >= 808 - DesignCanvas.heightSlack) {
          expect(title.left, closeTo(16 * scale, 1.5));
        }
      }
      await tester.tap(find.bySemanticsLabel('공지 및 알림'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.bySemanticsLabel('마이페이지'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await closeApp(tester, app);
    });
  }

  testWidgets('폰 글꼴을 크게 해도 고정 좌표 화면의 글자는 커지지 않는다', (tester) async {
    await setPhone(tester, const Size(384, 832));
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final app = await openApp(tester, loggedOut: true);
    expect(tester.takeException(), isNull);
    final scale = DesignCanvas.scaleFor(384);
    final button = tester.getRect(find.byKey(const Key('loginButton')));
    expect(button.width, closeTo(349 * scale, 1.5));
    await closeApp(tester, app);
  });
}
