import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/core/models.dart';

import 'support/fake_auth.dart';
import 'support/test_app.dart';

/// 성별에 맞는 세탁실만 보인다: 남자 → 남자 세탁실 1·2, 여자 → 여자 세탁실.
void main() {
  UserProfile withGender(Gender? gender) => UserProfile(
    userId: testUser.userId,
    email: testUser.email,
    name: testUser.name,
    number: testUser.number,
    isAdmin: false,
    gender: gender,
  );

  testWidgets('남자는 남자 세탁실 1·2만 본다', (tester) async {
    final app = await openApp(
      tester,
      auth: FakeAuthRepository(profile: withGender(Gender.male)),
    );
    expect(find.byKey(const Key('roomTab0')), findsOneWidget);
    expect(find.byKey(const Key('roomTab1')), findsOneWidget);
    expect(find.byKey(const Key('roomTab2')), findsNothing);
    expect(find.text('여자 세탁실'), findsNothing);
    await closeApp(tester, app);
  });

  testWidgets('여자는 여자 세탁실만 본다', (tester) async {
    final app = await openApp(
      tester,
      auth: FakeAuthRepository(profile: withGender(Gender.female)),
    );
    expect(find.byKey(const Key('roomTab2')), findsOneWidget);
    expect(find.byKey(const Key('roomTab0')), findsNothing);
    expect(find.text('남자 세탁실 1'), findsNothing);
    await closeApp(tester, app);
  });

  testWidgets('성별을 아직 안 정한 계정과 관리자는 모두 본다', (tester) async {
    var app = await openApp(tester);
    expect(find.byKey(const Key('roomTab0')), findsOneWidget);
    expect(find.byKey(const Key('roomTab2')), findsOneWidget);
    await closeApp(tester, app);

    app = await openApp(tester, auth: FakeAuthRepository(profile: testAdmin));
    expect(find.byKey(const Key('roomTab0')), findsOneWidget);
    expect(find.byKey(const Key('roomTab2')), findsOneWidget);
    await closeApp(tester, app);
  });
}
