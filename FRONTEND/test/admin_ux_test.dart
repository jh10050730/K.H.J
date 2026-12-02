import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_admin.dart';
import 'support/fake_auth.dart';
import 'support/test_app.dart';

/// 관리자 화면을 실제로 둘러보며 찾은 버그들의 재현 테스트.
void main() {
  Future<TestApp> openAdmin(
    WidgetTester tester, {
    FakeAdminRepository? admin,
  }) => openApp(
    tester,
    auth: FakeAuthRepository(profile: testAdmin),
    admin: admin,
  );

  Future<void> systemBack(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  Future<void> openNoticeTab(WidgetTester tester) async {
    await tester.tap(find.bySemanticsLabel('공지 및 알림'));
    await tester.pumpAndSettle();
  }

  testWidgets('글 작성 버튼 글자가 버튼 안에 보인다', (tester) async {
    final app = await openAdmin(tester);
    await openNoticeTab(tester);
    final button = tester.getRect(find.byKey(const Key('adminWriteButton')));
    final label = tester.getRect(find.text('글 작성'));
    expect(button.contains(label.center), isTrue);
    await closeApp(tester, app);
  });

  testWidgets('톱니바퀴는 옛 메뉴 대신 설정 화면을 연다', (tester) async {
    final app = await openAdmin(tester);
    await tester.tap(find.bySemanticsLabel('설정'));
    await tester.pumpAndSettle();
    expect(find.text('화면 모드'), findsOneWidget);
    expect(find.text('안녕하세요'), findsNothing);
    // 관리자에게는 건조 알림 설정이 없다.
    expect(find.text('앱 안 건조 완료 알림'), findsNothing);
    await systemBack(tester);
    expect(find.text('화면 모드'), findsNothing);
    expect(find.text('건조기 현황'), findsWidgets);
    await closeApp(tester, app);
  });

  testWidgets('시스템 뒤로 가기는 글쓰기 화면을 닫고 앱을 끄지 않는다', (tester) async {
    final app = await openAdmin(tester);
    await openNoticeTab(tester);
    await tester.tap(find.byKey(const Key('adminWriteButton')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('adminNoticeTitle')), findsOneWidget);
    await systemBack(tester);
    expect(find.byKey(const Key('adminNoticeTitle')), findsNothing);
    expect(find.byKey(const Key('adminWriteButton')), findsOneWidget);
    await closeApp(tester, app);
  });

  testWidgets('시스템 뒤로 가기는 열린 건조기 시트를 먼저 닫는다', (tester) async {
    final app = await openAdmin(tester);
    await tester.tap(find.text('M1'));
    await tester.pumpAndSettle();
    expect(find.text('이용 불가 설정'), findsOneWidget);
    await systemBack(tester);
    expect(find.text('이용 불가 설정'), findsNothing);
    expect(find.text('건조기 현황'), findsWidgets);
    await closeApp(tester, app);
  });

  testWidgets('다른 탭에서 뒤로 가기는 건조기 현황으로 돌아온다', (tester) async {
    final app = await openAdmin(tester);
    await tester.tap(find.bySemanticsLabel('마이페이지'));
    await tester.pumpAndSettle();
    await systemBack(tester);
    expect(find.text('건조기 현황'), findsWidgets);
    await closeApp(tester, app);
  });

  testWidgets('공지·문의 목록에 디자인 시안용 고양이 사진이 나오지 않는다', (tester) async {
    final admin = FakeAdminRepository()..inquiryList = [inquiry('i1')];
    final app = await openAdmin(tester, admin: admin);
    await openNoticeTab(tester);
    await tester.tap(find.text('문의 사항'));
    await tester.pumpAndSettle();
    expect(find.text('건조기가 고장 났어요'), findsOneWidget);
    final thumbs = find.byWidgetPredicate(
      (widget) =>
          widget is Image &&
          widget.image is AssetImage &&
          (widget.image as AssetImage).assetName.contains('notice_thumb'),
    );
    expect(thumbs, findsNothing);
    await closeApp(tester, app);
  });

  testWidgets('글쓰기 화면에는 동작하지 않는 이미지 첨부 버튼이 없다', (tester) async {
    final app = await openAdmin(tester);
    await openNoticeTab(tester);
    await tester.tap(find.byKey(const Key('adminWriteButton')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('adminAttachImage')), findsNothing);
    await closeApp(tester, app);
  });
}
