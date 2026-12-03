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

  Future<void> openProfile(WidgetTester tester) async {
    await tester.tap(find.bySemanticsLabel('마이페이지'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(testUser.email));
    await tester.pumpAndSettle();
  }

  testWidgets('가입 때 정한 성별은 프로필에서 바꿀 수 없다', (tester) async {
    final auth = FakeAuthRepository(profile: withGender(Gender.male));
    final app = await openApp(tester, auth: auth);
    await openProfile(tester);
    expect(find.text('가입할 때 정한 성별은 바꿀 수 없어요.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('signupGender_female')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('saveProfile')));
    await tester.pumpAndSettle();
    expect(auth.calls.where((c) => c.startsWith('updateProfile')), isEmpty);
    expect(auth.profile.gender, Gender.male);
    await closeApp(tester, app);
  });

  testWidgets('성별이 없는 기존 계정은 확인 후 한 번 정할 수 있다', (tester) async {
    final auth = FakeAuthRepository(profile: withGender(null));
    final app = await openApp(tester, auth: auth);
    await openProfile(tester);
    await tester.tap(find.byKey(const Key('signupGender_female')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('saveProfile')));
    await tester.pumpAndSettle();
    expect(find.text('성별을 여자로 정할까요?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirmGender')));
    await tester.pumpAndSettle();
    expect(auth.profile.gender, Gender.female);
    expect(auth.calls, contains('updateProfile:null:null:female'));
    await closeApp(tester, app);
  });
}
