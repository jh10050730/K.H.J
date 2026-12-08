import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/widgets.dart';

import 'support/test_app.dart';

Future<void> _openForgot(WidgetTester tester) async {
  await tester.tap(find.textContaining('비밀번호를 잊으셨다면?'));
  await tester.pumpAndSettle();
}

Future<void> _fill(
  WidgetTester tester, {
  String grade = '2',
  String classroom = '4',
  String number = '16',
  String name = '김예준',
  String email = 'kim@dsm.hs.kr',
}) async {
  await tester.enterText(find.byKey(const Key('findGrade')), grade);
  await tester.enterText(find.byKey(const Key('findClassroom')), classroom);
  await tester.enterText(find.byKey(const Key('findNumber')), number);
  await tester.enterText(find.byKey(const Key('findName')), name);
  await tester.enterText(find.byKey(const Key('findEmail')), email);
  await tester.pump();
}

void main() {
  testWidgets('비밀번호 찾기: 이메일 형식이 틀리면 발송 버튼에 안내가 뜬다', (tester) async {
    final app = await openApp(tester, loggedOut: true);
    await _openForgot(tester);
    await _fill(tester, email: '5555');
    await tester.tap(find.text('인증 번호 발송'));
    await tester.pump();
    expect(find.text(keepWords('이메일 형식이 올바르지 않아요.')), findsOneWidget);
    expect(
      app.auth.calls.where((c) => c.startsWith('forgotPassword')),
      isEmpty,
    );
    await closeApp(tester, app);
  });

  testWidgets('비밀번호 찾기: 학년·반·번호 자릿수가 틀리면 안내가 뜬다', (tester) async {
    final app = await openApp(tester, loggedOut: true);
    await _openForgot(tester);
    await _fill(tester, grade: '5555', classroom: '555', number: '555');
    await tester.tap(find.text('인증 번호 발송'));
    await tester.pump();
    expect(
      find.text(keepWords('학년·반은 숫자 1자리, 번호는 1~2자리로 입력해 주세요.')),
      findsOneWidget,
    );
    expect(
      app.auth.calls.where((c) => c.startsWith('forgotPassword')),
      isEmpty,
    );
    await closeApp(tester, app);
  });

  testWidgets('비밀번호 찾기: 빈 칸이 있으면 안내가 뜬다', (tester) async {
    final app = await openApp(tester, loggedOut: true);
    await _openForgot(tester);
    await tester.tap(find.text('인증 번호 발송'));
    await tester.pump();
    expect(find.text(keepWords('모든 칸을 입력해 주세요.')), findsOneWidget);
    await closeApp(tester, app);
  });

  testWidgets('회원가입: 학번을 고르지 않고 다음을 누르면 안내가 뜬다', (tester) async {
    final app = await openApp(tester, loggedOut: true);
    await tester.tap(find.byKey(const Key('openSignup')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('signupNext')));
    await tester.pump();
    expect(find.text(keepWords('학년·반·번호를 모두 골라 주세요.')), findsOneWidget);
    await closeApp(tester, app);
  });
}
