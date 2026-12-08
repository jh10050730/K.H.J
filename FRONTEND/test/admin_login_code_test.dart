import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/widgets.dart';

import 'support/fake_auth.dart';
import 'support/test_app.dart';

/// 관리자 로그인 2단계: 비밀번호 다음에 이메일 인증번호를 입력해야 들어간다.
void main() {
  Future<void> enterLogin(WidgetTester tester) async {
    await tester.enterText(find.byKey(const Key('loginId')), testAdmin.email);
    await tester.enterText(find.byKey(const Key('loginPassword')), 'password1');
    await tester.tap(find.byKey(const Key('loginButton')));
    await tester.pumpAndSettle();
  }

  testWidgets('관리자는 인증번호를 맞게 넣어야 로그인된다', (tester) async {
    final auth = FakeAuthRepository(profile: testAdmin)
      ..requireLoginCode = true;
    final app = await openApp(tester, auth: auth, loggedOut: true);
    await enterLogin(tester);
    expect(find.text('관리자 로그인 인증'), findsOneWidget);
    // 인증번호를 받을 이메일 두 개 중 하나를 고른다(고르기 전에는 보내지 않음).
    expect(find.text('jh1*****@gmail.com'), findsOneWidget);
    expect(find.text('kim*****@gmail.com'), findsOneWidget);
    expect(auth.calls.where((c) => c.startsWith('loginCode')), isEmpty);
    await tester.tap(find.byKey(const Key('loginCodeEmail1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('loginCodeSend')));
    await tester.pumpAndSettle();
    expect(auth.calls, contains('loginCode:${testAdmin.email}:1'));
    expect(find.textContaining('kim*****@gmail.com(으)로 보낸'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('loginCode')), '000000');
    await tester.tap(find.byKey(const Key('loginCodeSubmit')));
    await tester.pumpAndSettle();
    expect(
      find.text(keepWords('인증번호가 올바르지 않습니다. 다시 확인해 주세요.')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('loginButton')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('loginCode')), '123456');
    await tester.tap(find.byKey(const Key('loginCodeSubmit')));
    await tester.pumpAndSettle();
    expect(find.text('관리자 로그인 인증'), findsNothing);
    expect(find.byKey(const Key('loginButton')), findsNothing);
    expect(auth.calls, contains('verifyLoginCode:${testAdmin.email}:123456'));
    await closeApp(tester, app);
  });

  testWidgets('인증번호 창을 취소하면 로그인 화면에 남는다', (tester) async {
    final auth = FakeAuthRepository(profile: testAdmin)
      ..requireLoginCode = true;
    final app = await openApp(tester, auth: auth, loggedOut: true);
    await enterLogin(tester);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('loginButton')), findsOneWidget);
    expect(app.services.session.pendingCodeEmail, isNull);
    await closeApp(tester, app);
  });
}
