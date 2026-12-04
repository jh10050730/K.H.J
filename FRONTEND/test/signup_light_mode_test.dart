import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/app_theme.dart';

import 'support/test_app.dart';

/// 라이트 모드에서 회원가입 학년·반·번호 선택지와 고른 값이 배경과 같은 흰색으로 묻히지 않는다.
void main() {
  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('${mode.name} 모드: 학년 선택지와 고른 값이 보이는 색이다', (tester) async {
      final app = await openApp(tester, loggedOut: true);
      await app.state.setThemeMode(mode);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('openSignup')));
      await tester.pumpAndSettle();
      final expected = tester
          .element(find.byKey(const Key('signupGrade')))
          .jhy
          .text;

      Color colorOf(Finder finder) =>
          tester.renderObject<RenderParagraph>(finder).text.style!.color!;

      await tester.tap(find.byKey(const Key('signupGrade')));
      await tester.pumpAndSettle();
      // 펼친 목록의 선택지(맨 위 항목 포함).
      for (final label in ['1학년', '2학년', '3학년']) {
        expect(colorOf(find.text(label).last), expected, reason: label);
      }
      await tester.tap(find.text('2학년').last);
      await tester.pumpAndSettle();
      // 칸에 보이는 고른 값.
      expect(colorOf(find.text('2학년').first), expected);
      await closeApp(tester, app);
    });
  }
}
