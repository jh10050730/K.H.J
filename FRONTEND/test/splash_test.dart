import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/app_theme.dart';
import 'package:jhy_flutter_app/screens/splash_screen.dart';

void main() {
  Widget wrap(Widget child) =>
      MaterialApp(theme: buildJhyTheme(Brightness.dark), home: child);

  testWidgets('오래 걸리면 서버를 깨우는 중이라고 알려 준다', (tester) async {
    await tester.pumpWidget(wrap(const LoadingSplash()));
    expect(find.text('건조기 현황을 불러오는 중이에요'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('서버를 깨우는 중이에요'), findsOneWidget);
    expect(find.textContaining('최대 1분'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('연결에 실패하면 다시 시도와 로그인 화면 이동 버튼을 보여 준다', (tester) async {
    var retried = 0;
    var skipped = 0;
    await tester.pumpWidget(
      wrap(
        LoadingSplash(
          error: '서버와 통신에 실패했어요.',
          onRetry: () => retried++,
          onSkip: () => skipped++,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('서버에 연결하지 못했어요'), findsOneWidget);
    expect(find.text('서버와 통신에 실패했어요.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('splashRetry')));
    await tester.tap(find.byKey(const Key('splashSkip')));
    expect(retried, 1);
    expect(skipped, 1);
  });
}
