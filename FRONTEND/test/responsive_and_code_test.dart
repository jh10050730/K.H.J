import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/core/api_client.dart';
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
    testWidgets('$name: 로그인·회원가입 화면이 폭에 맞게 놓이고 넘치지 않는다', (tester) async {
      await setPhone(tester, size);
      final app = await openApp(tester, loggedOut: true);
      expect(tester.takeException(), isNull);
      // 반응형: 버튼은 좌우 20 여백을 둔 전체 폭(태블릿은 가운데 480 폭)이고 화면 안에 있다.
      final width = math.min(size.width, 480.0) - 40;
      final button = tester.getRect(find.byKey(const Key('loginButton')));
      expect(button.width, closeTo(width, 1));
      expect(button.left, closeTo((size.width - width) / 2, 1));
      expect(button.bottom, lessThanOrEqualTo(size.height));
      await tester.tap(find.byKey(const Key('openSignup')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final next = tester.getRect(find.byKey(const Key('signupNext')));
      expect(next.width, closeTo(width, 1));
      expect(next.bottom, lessThanOrEqualTo(size.height));
      await closeApp(tester, app);
    });

    testWidgets('$name: 홈 화면 제목이 폭에 맞게 놓이고 넘치지 않는다', (tester) async {
      await setPhone(tester, size);
      final app = await openApp(tester);
      expect(tester.takeException(), isNull);
      final title = tester.getRect(find.text('건조기 현황'));
      expect(title.left, greaterThan(0));
      expect(title.right, lessThan(size.width));
      // 반응형: 제목은 화면 크기와 관계없이 왼쪽 여백 16(태블릿은 가운데 480 폭 안에서 16).
      final left = (size.width - math.min(size.width, 480.0)) / 2;
      expect(title.left, closeTo(left + 16, 1));
      // 지도는 화면 안에 들어가고, 아래 메뉴와 겹치지 않는다.
      final map = tester.getRect(find.byKey(const Key('homeMapArea')));
      expect(map.right, lessThanOrEqualTo(size.width + .5));
      expect(map.width, greaterThan(200));
      await tester.tap(find.bySemanticsLabel('공지 및 알림'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.bySemanticsLabel('마이페이지'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await closeApp(tester, app);
    });
  }

  testWidgets('폰 글꼴을 크게 해도 로그인 화면이 넘치지 않고 오류 문구와 겹치지 않는다', (tester) async {
    await setPhone(tester, const Size(360, 640));
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final auth = FakeAuthRepository(profile: testUser)
      ..loginError = ApiException(
        '아이디 또는 비밀번호가 틀렸습니다. 잠시 후 다시 시도해 주세요. 여러 번 틀리면 잠시 로그인이 제한돼요.',
      );
    final app = await openApp(tester, auth: auth, loggedOut: true);
    expect(tester.takeException(), isNull);
    await tester.enterText(find.byKey(const Key('loginId')), testUser.email);
    await tester.enterText(
      find.byKey(const Key('loginPassword')),
      'wrong-pass',
    );
    await tester.tap(find.byKey(const Key('loginButton')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final error = tester.getRect(find.byKey(const Key('loginError')));
    final check = tester.getRect(find.byKey(const Key('autoLoginCheck')));
    expect(error.top, greaterThanOrEqualTo(check.bottom));
    await closeApp(tester, app);
  });
}
