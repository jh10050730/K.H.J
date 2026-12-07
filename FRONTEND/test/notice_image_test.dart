import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/core/models.dart';
import 'package:jhy_flutter_app/screens/admin_screens.dart';

import 'support/fake_admin.dart';
import 'support/fake_auth.dart';
import 'support/fake_repository.dart';
import 'support/test_app.dart';

Notice notice(String id, {String? imageUrl, bool pinned = false}) => Notice(
  id: id,
  title: '공지 $id',
  content: '본문 $id',
  pinned: pinned,
  createdAt: DateTime.utc(2026, 12, 1),
  updatedAt: DateTime.utc(2026, 12, 1),
  imageUrl: imageUrl,
);

final _png = Uint8List.fromList([
  0x89,
  0x50,
  0x4e,
  0x47,
  0x0d,
  0x0a,
  0x1a,
  0x0a,
]);

Future<void> openNoticeTab(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('공지 및 알림'));
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() {
    pickNoticeImage = () async => null;
  });

  testWidgets('사진이 없는 공지는 썸네일 자리 없이, 사진이 있는 공지만 썸네일을 보여 준다', (tester) async {
    final repo = FakeRepository()
      ..noticeList = [
        notice('a'),
        notice('b', imageUrl: '/api/v1/notices/b/image?v=1'),
      ];
    final app = await openApp(tester, repo: repo);
    await openNoticeTab(tester);
    expect(find.text('공지 a'), findsOneWidget);
    expect(find.text('공지 b'), findsOneWidget);
    // 예전에는 모든 공지에 Figma 시안의 임시 사진이 붙었다.
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is AssetImage &&
            (w.image as AssetImage).assetName.contains('notice_thumb'),
      ),
      findsNothing,
    );
    expect(find.byKey(const Key('noticeThumb')), findsOneWidget);
    // 사진 없는 공지 제목은 오른쪽 끝까지 쓴다.
    final titleA = tester.getRect(find.text('공지 a'));
    final thumb = tester.getRect(find.byKey(const Key('noticeThumb')));
    expect(titleA.top, lessThan(thumb.top));
    await tester.tap(find.text('공지 b'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('noticeImage')), findsOneWidget);
    // 목록 카드에는 본문 미리보기가, 공지 창에는 본문 전체가 보인다.
    expect(
      find.descendant(
        of: find.byKey(const Key('noticeDetail')),
        matching: find.text('본문 b'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('noticePreview')), findsNWidgets(2));
    await tester.tap(find.text('확인'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('공지 a'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('noticeImage')), findsNothing);
    await tester.tap(find.text('확인'));
    await tester.pumpAndSettle();
    await closeApp(tester, app);
  });

  testWidgets('관리자는 글쓰기에서 사진을 골라 함께 게시한다', (tester) async {
    pickNoticeImage = () async => _png;
    final admin = FakeAdminRepository();
    final app = await openApp(
      tester,
      auth: FakeAuthRepository(profile: testAdmin),
      admin: admin,
    );
    await openNoticeTab(tester);
    await tester.tap(find.byKey(const Key('adminWriteButton')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('adminNoticeTitle')), '사진 공지');
    await tester.enterText(find.byKey(const Key('adminNoticeBody')), '본문');
    await tester.pump();
    expect(find.byKey(const Key('adminNoticeImagePreview')), findsNothing);
    await tester.tap(find.byKey(const Key('adminNoticeAddImage')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('adminNoticeImagePreview')), findsOneWidget);
    expect(find.text('사진 바꾸기'), findsOneWidget);
    // 뺐다가 다시 넣을 수 있다.
    await tester.tap(find.byKey(const Key('adminNoticeRemoveImage')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('adminNoticeImagePreview')), findsNothing);
    await tester.tap(find.byKey(const Key('adminNoticeAddImage')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('adminSubmitNotice')));
    await tester.pumpAndSettle();
    expect(admin.calls, contains('createNotice:사진 공지:본문:true'));
    expect(admin.calls, contains('setNoticeImage:n1:${_png.length}'));
    expect(admin.noticeList.first.imageUrl, isNotNull);
    await closeApp(tester, app);
  });

  testWidgets('사진 없이 게시하면 사진을 올리지 않는다', (tester) async {
    final admin = FakeAdminRepository();
    final app = await openApp(
      tester,
      auth: FakeAuthRepository(profile: testAdmin),
      admin: admin,
    );
    await openNoticeTab(tester);
    await tester.tap(find.byKey(const Key('adminWriteButton')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('adminNoticeTitle')), '글만');
    await tester.enterText(find.byKey(const Key('adminNoticeBody')), '본문');
    await tester.pump();
    await tester.tap(find.byKey(const Key('adminSubmitNotice')));
    await tester.pumpAndSettle();
    expect(admin.calls, contains('createNotice:글만:본문:true'));
    expect(admin.calls.where((c) => c.startsWith('setNoticeImage')), isEmpty);
    await closeApp(tester, app);
  });

  testWidgets('이미 올린 공지에 사진을 넣고 뺄 수 있다', (tester) async {
    pickNoticeImage = () async => _png;
    final admin = FakeAdminRepository()..noticeList = [notice('n9')];
    final app = await openApp(
      tester,
      auth: FakeAuthRepository(profile: testAdmin),
      admin: admin,
    );
    await openNoticeTab(tester);
    await tester.tap(find.text('공지 n9'));
    await tester.pumpAndSettle();
    expect(find.text('사진 넣기'), findsOneWidget);
    await tester.tap(find.byKey(const Key('adminEditNoticeImage')));
    await tester.pumpAndSettle();
    expect(admin.calls, contains('setNoticeImage:n9:${_png.length}'));
    expect(find.text('공지에 사진을 넣었어요.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('공지 n9'));
    await tester.pumpAndSettle();
    expect(find.text('사진 빼기'), findsOneWidget);
    await tester.tap(find.byKey(const Key('adminEditNoticeImage')));
    await tester.pumpAndSettle();
    expect(admin.calls, contains('deleteNoticeImage:n9'));
    expect(admin.noticeList.first.imageUrl, isNull);
    await closeApp(tester, app);
  });
}
