import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/core/models.dart';

import 'support/fake_admin.dart';
import 'support/fake_auth.dart';
import 'support/fake_repository.dart';
import 'support/test_app.dart';

/// 홈 위쪽 공지 띠: 관리자가 '홈 화면에 공지로 띄우기'를 켠 공지만 보인다.
void main() {
  Notice notice(String id, String title, {bool pinned = false}) => Notice(
    id: id,
    title: title,
    content: '$title 본문',
    pinned: pinned,
    createdAt: DateTime.utc(2026, 12, 4),
    updatedAt: DateTime.utc(2026, 12, 4),
  );

  FakeRepository repoWith(List<Notice> notices) => FakeRepository()
    ..deviceList = [device('demo-01')]
    ..noticeList = notices;

  testWidgets('고정 공지가 있으면 홈에 공지 띠가 보이고 누르면 내용이 열린다', (tester) async {
    final app = await openApp(
      tester,
      repo: repoWith([
        notice('n1', '세탁실 점검 안내', pinned: true),
        notice('n2', '일반 공지'),
      ]),
    );
    expect(find.byKey(const Key('homeNoticeBanner')), findsOneWidget);
    expect(find.text('세탁실 점검 안내'), findsOneWidget);
    expect(find.text('일반 공지'), findsNothing);
    expect(find.byKey(const Key('homeSubtitle')), findsNothing);

    await tester.tap(find.byKey(const Key('homeNoticeBanner')));
    await tester.pumpAndSettle();
    expect(find.text('세탁실 점검 안내 본문'), findsOneWidget);
    await tester.tap(find.text('확인'));
    await tester.pumpAndSettle();
    await closeApp(tester, app);
  });

  testWidgets('고정 공지가 여러 개면 "외 N건"으로 알린다', (tester) async {
    final app = await openApp(
      tester,
      repo: repoWith([
        notice('n1', '첫 공지', pinned: true),
        notice('n2', '둘째 공지', pinned: true),
      ]),
    );
    expect(find.text(' 외 1건'), findsOneWidget);
    await closeApp(tester, app);
  });

  testWidgets('고정 공지가 없으면 예전처럼 안내 문구를 보여 준다', (tester) async {
    final app = await openApp(tester, repo: repoWith([notice('n1', '일반 공지')]));
    expect(find.byKey(const Key('homeNoticeBanner')), findsNothing);
    expect(find.byKey(const Key('homeSubtitle')), findsOneWidget);
    await closeApp(tester, app);
  });

  testWidgets('관리자는 글을 쓸 때 홈에 띄울지 고를 수 있다', (tester) async {
    final admin = FakeAdminRepository();
    final app = await openApp(
      tester,
      auth: FakeAuthRepository(profile: testAdmin),
      admin: admin,
    );
    await tester.tap(find.bySemanticsLabel('공지 및 알림'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('adminWriteButton')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('adminNoticeTitle')), '점검');
    await tester.enterText(find.byKey(const Key('adminNoticeBody')), '내일 점검');
    await tester.tap(find.byKey(const Key('adminNoticePinned')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('adminSubmitNotice')));
    await tester.pumpAndSettle();
    expect(admin.calls, contains('createNotice:점검:내일 점검:true'));
    expect(find.text('공지를 게시하고 홈 화면에 띄웠어요.'), findsOneWidget);
    await closeApp(tester, app);
  });

  testWidgets('관리자는 이미 쓴 공지를 홈에 띄우거나 내릴 수 있다', (tester) async {
    final admin = FakeAdminRepository()..noticeList = [notice('n1', '안내')];
    final app = await openApp(
      tester,
      auth: FakeAuthRepository(profile: testAdmin),
      admin: admin,
    );
    await tester.tap(find.bySemanticsLabel('공지 및 알림'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('안내'));
    await tester.pumpAndSettle();
    expect(find.text('홈에 공지로 띄우기'), findsOneWidget);
    await tester.tap(find.byKey(const Key('adminTogglePin')));
    await tester.pumpAndSettle();
    expect(admin.calls, contains('setNoticePinned:n1:true'));
    expect(admin.noticeList.single.pinned, isTrue);

    await tester.tap(find.text('안내'));
    await tester.pumpAndSettle();
    expect(find.text('홈에서 내리기'), findsOneWidget);
    await tester.tap(find.byKey(const Key('adminTogglePin')));
    await tester.pumpAndSettle();
    expect(admin.calls, contains('setNoticePinned:n1:false'));
    await closeApp(tester, app);
  });
}
