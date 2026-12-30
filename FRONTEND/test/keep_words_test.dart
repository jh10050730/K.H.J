import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/core/models.dart';
import 'package:jhy_flutter_app/widgets.dart';

import 'support/fake_repository.dart';
import 'support/test_app.dart';

void main() {
  group('keepWords', () {
    test('한글 단어 안에서만 줄바꿈을 막고 띄어쓰기는 그대로 둔다', () {
      final text = keepWords('건조기 앱에 오신 것을 환영합니다');
      expect(text.replaceAll('⁠', ''), '건조기 앱에 오신 것을 환영합니다');
      // 띄어쓰기 앞뒤에는 결합 문자를 넣지 않는다.
      expect(text.split(' ').length, 5);
      expect(text, contains('환⁠영⁠합⁠니⁠다'));
      expect(text, isNot(contains('⁠ ')));
      expect(text, isNot(contains(' ⁠')));
    });

    test('숫자·문장부호가 한글에 붙어 있으면 함께 묶는다', () {
      // 숫자끼리는 원래 끊기지 않으므로 한글과 맞닿은 곳에만 넣는다.
      expect(keepWords('10일.'), '10⁠일⁠.');
      expect(keepWords('줄\n바꿈'), '줄\n바⁠꿈');
    });

    test('한글이 없는 단어는 건드리지 않는다', () {
      expect(keepWords('https://khj-backend.onrender.com abc'), 'https://khj-backend.onrender.com abc');
      expect(keepWords(''), '');
    });
  });

  testWidgets('공지 상세의 본문 복사 버튼은 원래 본문을 복사한다', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final repo = FakeRepository()
      ..noticeList = [
        Notice(
          id: 'n1',
          title: '점검 안내',
          content: '내일 오전에\n점검합니다.',
          pinned: false,
          createdAt: DateTime.utc(2026, 12, 1),
          updatedAt: DateTime.utc(2026, 12, 1),
        ),
      ];
    final app = await openApp(tester, repo: repo);
    await tester.tap(find.bySemanticsLabel('공지 및 알림'));
    await tester.pumpAndSettle();
    await tester.tap(shown('점검 안내'));
    await tester.pumpAndSettle();
    final copy = find.byKey(const Key('noticeCopy'));
    await tester.ensureVisible(copy);
    await tester.tap(copy);
    await tester.pumpAndSettle();
    expect(copied, '내일 오전에\n점검합니다.');
    expect(find.text('공지 본문을 복사했어요.'), findsOneWidget);
    await closeApp(tester, app);
  });
}
