import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_app.dart';

void main() {
  testWidgets('모든 세탁실은 처음에 1층을 앞에 보여 준다', (tester) async {
    final app = await openApp(tester);
    for (final room in ['남자 세탁실 1', '남자 세탁실 2']) {
      await tester.tap(find.text(room).first);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('1층 (보는 중)'), findsOneWidget, reason: room);
    }
    await closeApp(tester, app);
  });

  testWidgets('여자 세탁실은 1층 판만 있다', (tester) async {
    final app = await openApp(tester);
    await tester.tap(find.text('여자 세탁실').first);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('1층 (보는 중)'), findsOneWidget);
    expect(find.bySemanticsLabel('2층'), findsNothing);
    expect(find.byKey(const Key('rearFloor')), findsNothing);
    // 판 하나는 지도 가운데에 놓인다.
    final plate = tester.getRect(find.byKey(const Key('activeFloor1')));
    final pager = tester.getRect(find.byKey(const Key('roomPager')));
    expect((plate.center.dx - pager.center.dx).abs(), lessThan(2));
    await closeApp(tester, app);
  });
}
