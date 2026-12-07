import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/core/models.dart';

import 'support/fake_admin.dart';
import 'support/fake_auth.dart';
import 'support/fake_repository.dart';
import 'support/test_app.dart';

/// 홈 위쪽 공지 띠: 고정 공지가 있으면 그것, 없으면 가장 최근 공지가 보인다.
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
    // 안내 문구는 그대로 두고, 공지 띠는 '건조기 현황' 제목 위에 둔다.
    expect(find.byKey(const Key('homeSubtitle')), findsOneWidget);
    expect(
      tester.getRect(find.byKey(const Key('homeNoticeBanner'))).bottom,
      lessThan(tester.getRect(find.text('건조기 현황')).top),
    );

    await tester.tap(find.byKey(const Key('homeNoticeBanner')));
    await tester.pumpAndSettle();
    // 공지 띠를 누르면 공지 상세 화면으로 들어간다.
    expect(find.byKey(const Key('noticeDetail')), findsOneWidget);
    expect(find.text('세탁실 점검 안내 본문'), findsOneWidget);
    await tester.tap(find.byTooltip('뒤로 가기'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('noticeDetail')), findsNothing);
    expect(find.byKey(const Key('homeNoticeBanner')), findsOneWidget);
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

  testWidgets('고정 공지가 없으면 가장 최근 공지 하나가 보인다', (tester) async {
    final app = await openApp(
      tester,
      repo: repoWith([notice('n2', '최근 공지'), notice('n1', '예전 공지')]),
    );
    expect(find.byKey(const Key('homeNoticeBanner')), findsOneWidget);
    expect(find.text('최근 공지'), findsOneWidget);
    expect(find.text('예전 공지'), findsNothing);
    expect(find.textContaining('외 '), findsNothing);
    await closeApp(tester, app);
  });

  testWidgets('공지가 하나도 없으면 예전처럼 안내 문구를 보여 준다', (tester) async {
    final app = await openApp(tester, repo: repoWith([]));
    expect(find.byKey(const Key('homeNoticeBanner')), findsNothing);
    expect(find.byKey(const Key('homeSubtitle')), findsOneWidget);
    await closeApp(tester, app);
  });

  testWidgets('새 공지는 기본으로 홈에 고정되고, 체크를 풀면 목록에만 올라간다', (tester) async {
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
    await tester.pump();
    await tester.tap(find.byKey(const Key('adminSubmitNotice')));
    await tester.pumpAndSettle();
    expect(admin.calls, contains('createNotice:점검:내일 점검:true'));
    expect(find.text('공지를 게시하고 홈 화면에 고정했어요.'), findsOneWidget);

    // 체크를 풀고 올리면 고정하지 않는다.
    await tester.tap(find.byKey(const Key('adminWriteButton')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('adminNoticeTitle')), '참고');
    await tester.enterText(find.byKey(const Key('adminNoticeBody')), '읽어 보세요');
    await tester.tap(find.byKey(const Key('adminNoticePinned')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('adminSubmitNotice')));
    await tester.pumpAndSettle();
    expect(admin.calls, contains('createNotice:참고:읽어 보세요:false'));
    await closeApp(tester, app);
  });

  testWidgets('관리자는 이미 쓴 공지를 홈에 고정하거나 풀 수 있다', (tester) async {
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
    expect(find.text('홈에 고정하기'), findsOneWidget);
    await tester.tap(find.byKey(const Key('adminTogglePin')));
    await tester.pumpAndSettle();
    expect(admin.calls, contains('setNoticePinned:n1:true'));
    expect(admin.noticeList.single.pinned, isTrue);

    await tester.tap(find.text('안내'));
    await tester.pumpAndSettle();
    expect(find.text('홈 고정 풀기'), findsOneWidget);
    await tester.tap(find.byKey(const Key('adminTogglePin')));
    await tester.pumpAndSettle();
    expect(admin.calls, contains('setNoticePinned:n1:false'));
    await closeApp(tester, app);
  });
}
