import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/core/layout.dart';

import 'support/test_app.dart';

/// 실제 세탁실 배치도(2026-12-05): 계단 쪽이 1번 줄, 1층=하단·2층=상단, 건조기만.
void main() {
  test('배치표는 제1세탁실 12대, 제2세탁실 14대이고 서버 장치 ID와 맞는다', () {
    expect(kDryerSpots.where((s) => s.room == 0), hasLength(12));
    expect(kDryerSpots.where((s) => s.room == 1), hasLength(14));
    expect(kDeviceIds, hasLength(26));
    for (final spot in kDryerSpots) {
      expect(kDeviceIds['${spot.room}:${spot.number}'], spot.deviceId);
      expect(spot.row, inInclusiveRange(1, kMapRows));
    }
    // 서버(BACKEND/services/dryer_layout.py)와 같은 이름 규칙.
    expect(kDryerSpots.first.deviceId, 'r1-left-1f-01');
    expect(spotFor(const DryerRef(1, 14))!.deviceId, 'r2-right-2f-08');
    expect(
      spotFor(const DryerRef(0, 1))!.positionLabel,
      '왼쪽 벽 · 1층 · 계단 쪽 1번째',
    );
    // 한 자리에 건조기가 둘 있으면 안 된다.
    final places = {
      for (final s in kDryerSpots) '${s.room}${s.wall}${s.floor}${s.row}',
    };
    expect(places, hasLength(26));
  });

  testWidgets('지도에 건조기가 실제 자리(왼쪽·오른쪽 벽, 계단 쪽부터)에 놓인다', (tester) async {
    final app = await openApp(tester);
    // 제1세탁실 1층: M1 = 왼쪽 벽 1번 줄, M2 = 오른쪽 벽 1번 줄, M3·M4 = 오른쪽 벽 7·8번 줄.
    final m1 = tester.getCenter(find.text('M1'));
    final m2 = tester.getCenter(find.text('M2'));
    final m3 = tester.getCenter(find.text('M3'));
    final m4 = tester.getCenter(find.text('M4'));
    expect(m1.dx, lessThan(m2.dx));
    expect(m1.dy, closeTo(m2.dy, 0.5));
    expect(m3.dx, closeTo(m2.dx, 0.5));
    expect(m3.dy, greaterThan(m2.dy));
    expect(m4.dy, greaterThan(m3.dy));
    // 줄 간격이 일정하다: 1번 → 7번 줄은 6칸, 7번 → 8번 줄은 1칸.
    final rowStep = m4.dy - m3.dy;
    expect(m3.dy - m2.dy, closeTo(rowStep * 6, 1));
    // 2층 건조기는 2층 판을 앞으로 가져와야 보인다.
    expect(find.text('M12'), findsOneWidget); // 뒤 판에 흐리게 있다
    final rear = tester.getRect(find.byKey(const Key('rearFloor')));
    await tester.tapAt(Offset(rear.right - 10, rear.center.dy));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('activeFloor2')), findsOneWidget);
    // 2층: M5 = 왼쪽 벽 1번 줄, M8 = 왼쪽 벽 9번 줄(출입구 쪽 끝).
    final m5 = tester.getCenter(find.text('M5'));
    final m8 = tester.getCenter(find.text('M8'));
    expect(m8.dx, closeTo(m5.dx, 0.5));
    expect(m8.dy - m5.dy, closeTo((m4.dy - m3.dy) * 8, 1));
    await closeApp(tester, app);
  });
}
