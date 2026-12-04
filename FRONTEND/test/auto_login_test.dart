import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/main.dart';

import 'support/fake_auth.dart';
import 'support/test_app.dart';

/// 자동 로그인: 체크하면 서버에 90일 로그인을 요청하고, 끄면 다음 실행 때 로그인 화면부터 나온다.
void main() {
  Future<void> logIn(WidgetTester tester, {required bool check}) async {
    await tester.enterText(find.byKey(const Key('loginId')), 'kim@dsm.hs.kr');
    await tester.enterText(find.byKey(const Key('loginPassword')), 'password1');
    if (check) {
      await tester.tap(find.byKey(const Key('autoLoginCheck')));
      await tester.pump();
    }
    await tester.tap(find.byKey(const Key('loginButton')));
    await tester.pumpAndSettle();
  }

  testWidgets('자동 로그인을 체크하면 서버에 remember를 보내고 선택을 기억한다', (tester) async {
    final app = await openApp(tester, loggedOut: true);
    expect(find.text('자동 로그인'), findsOneWidget);
    await logIn(tester, check: true);
    expect(app.auth.lastRemember, isTrue);
    expect(app.state.autoLogin, isTrue);
    expect(find.byKey(const Key('roomPager')), findsOneWidget);
    await closeApp(tester, app);
  });

  testWidgets('체크하지 않으면 remember=false로 로그인한다', (tester) async {
    final app = await openApp(tester, loggedOut: true);
    await logIn(tester, check: false);
    expect(app.auth.lastRemember, isFalse);
    expect(app.state.autoLogin, isFalse);
    await closeApp(tester, app);
  });

  testWidgets('자동 로그인을 끈 채 앱을 다시 켜면 로그인 화면부터 나온다', (tester) async {
    final app = await makeApp();
    app.state.autoLogin = false;
    await app.services.session.restore();
    expect(app.auth.forgotLocalSession, isTrue);
    expect(app.auth.calls, isNot(contains('me')));
    await tester.pumpWidget(JhyApp(services: app.services));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('loginButton')), findsOneWidget);
    await closeApp(tester, app);
  });

  testWidgets('자동 로그인을 켠 채 다시 켜면 저장된 로그인을 이어 쓴다', (tester) async {
    final app = await makeApp();
    app.state.autoLogin = true;
    await app.services.session.restore();
    expect(app.auth.forgotLocalSession, isFalse);
    expect(app.services.session.user, isNotNull);
    await tester.pumpWidget(JhyApp(services: app.services));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('roomPager')), findsOneWidget);
    await closeApp(tester, app);
  });

}
