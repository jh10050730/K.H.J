import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/core/models.dart';

import 'support/fake_repository.dart';
import 'support/test_app.dart';

void main() {
  testWidgets('알림 탭에서 개별과 전체 읽음을 처리한다', (tester) async {
    final repo = FakeRepository()
      ..notificationList = [
        for (final (id, minute, read) in [
          ('n1', 3, false),
          ('n2', 2, false),
          ('n3', 1, true),
        ])
          ServerNotification(
            id: id,
            type: 'run_end',
            deviceId: 'demo-01',
            state: 'completed',
            title: '건조 완료 $id',
            body: '',
            createdAt: DateTime.utc(2026, 12, 2, 9, minute),
            read: read,
          ),
      ];
    final app = await openApp(tester, repo: repo);
    try {
      await tester.tap(find.bySemanticsLabel('공지 및 알림'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('알림').first);
      await tester.pumpAndSettle();

      Finder row(int index) => find.byKey(Key('alertRow$index'));
      double opacity(int index) => tester
          .widget<AnimatedOpacity>(
            find.descendant(
              of: row(index),
              matching: find.byType(AnimatedOpacity),
            ),
          )
          .opacity;

      final unreadDot = find.byKey(const Key('alertUnreadDot'));
      String count() => tester
          .widget<Text>(find.byKey(const Key('alertCount')))
          .textSpan!
          .toPlainText();

      expect(opacity(0), 1);
      expect(opacity(2), lessThan(1));
      expect(unreadDot, findsNWidgets(2));
      expect(count(), '전체 3개  ·  안 읽음 2개');
      await tester.tap(row(0));
      await tester.pumpAndSettle();
      expect(opacity(0), lessThan(1));
      expect(opacity(1), 1);
      expect(unreadDot, findsOneWidget);

      await tester.tap(find.text('모두 읽음'));
      await tester.pumpAndSettle();
      expect(find.text('모두 읽음'), findsNothing);
      expect(opacity(1), lessThan(1));
      expect(unreadDot, findsNothing);
      expect(count(), '전체 3개');
      expect(repo.notificationReadRequests, [
        ['n1'],
        null,
      ]);
    } finally {
      await closeApp(tester, app);
    }
  });
}
