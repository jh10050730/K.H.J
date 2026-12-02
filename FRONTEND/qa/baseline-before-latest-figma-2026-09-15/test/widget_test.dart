import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/main.dart';

void main() {
  Finder activeMachine(String label) => find.descendant(
    of: find.byKey(const Key('activeFloor1')),
    matching: find.text(label),
  );
  testWidgets('층 전환, 진행바 채움, 하단 바 크기와 로그아웃 영역', (tester) async {
    await tester.pumpWidget(const JhyApp(mockRoleOverride: 'user'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('activeFloor1')), findsOneWidget);
    expect(find.byKey(const Key('floor1')), findsNothing);
    expect(find.byKey(const Key('floor2')), findsNothing);
    var rear = tester.getRect(find.byKey(const Key('rearFloor')));
    await tester.tapAt(Offset(rear.right - 10, rear.center.dy));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('activeFloor2')), findsOneWidget);
    expect(find.byKey(const Key('machineDetailTitle')), findsNothing);
    rear = tester.getRect(find.byKey(const Key('rearFloor')));
    await tester.tapAt(Offset(rear.left + 10, rear.center.dy));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('activeFloor1')), findsOneWidget);
    await tester.tap(find.text('M4'));
    await tester.pumpAndSettle();
    final fill = tester.getSize(find.byKey(const Key('machineProgressFill')));
    expect(fill.height, greaterThan(0));
    expect(fill.width, greaterThan(0));
    final title = tester.getRect(find.byKey(const Key('machineDetailTitle')));
    final dot = tester.getRect(find.byKey(const Key('machineDetailStatusDot')));
    expect(dot.left, greaterThan(title.right));
    expect(
      tester
          .widget<Text>(find.byKey(const Key('machineDetailTitle')))
          .style
          ?.fontSize,
      48,
    );
    final progress = tester.getRect(
      find.byKey(const Key('machineProgressFill')),
    );
    final action = tester.getRect(find.byKey(const Key('machineAlertButton')));
    expect(action.top - progress.bottom, inExclusiveRange(0, 40));
    final homeNav = tester.getSize(find.bySemanticsLabel('마이페이지'));
    await tester.tap(find.byTooltip('상세 닫기'));
    await tester.tap(find.bySemanticsLabel('마이페이지'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.bySemanticsLabel('마이페이지')), homeNav);
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -900),
    );
    await tester.pumpAndSettle();
    final logout = tester.getRect(find.byKey(const Key('logoutButton')));
    final nav = tester.getRect(find.bySemanticsLabel('마이페이지'));
    expect(logout.bottom, lessThan(nav.top));
    expect(tester.takeException(), isNull);
  });
  Future<void> loginAsUser(WidgetTester tester) async {
    await tester.pumpWidget(const JhyApp());
    await tester.enterText(find.byKey(const Key('loginId')), 'jhy');
    await tester.enterText(find.byKey(const Key('loginPassword')), '1234');
    await tester.tap(find.byKey(const Key('loginButton')));
    await tester.pumpAndSettle();
  }

  testWidgets('로그인 후 메인 화면과 내비게이션을 사용할 수 있다', (tester) async {
    await tester.pumpWidget(const JhyApp());

    expect(find.textContaining('건조기가 끝나는 순간,'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('loginId')), 'jhy');
    await tester.enterText(find.byKey(const Key('loginPassword')), '1234');
    await tester.tap(find.byKey(const Key('loginButton')));
    await tester.pumpAndSettle();

    expect(find.text('건조기 현황'), findsWidgets);

    await tester.tap(find.text('M2').first);
    await tester.pumpAndSettle();
    expect(find.text('현재 상태 : 사용 중'), findsOneWidget);
    await tester.tap(find.byTooltip('상세 닫기'));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('공지 및 알림'));
    await tester.pumpAndSettle();
    expect(find.text('세탁기 사용 관련 공지'), findsWidgets);

    await tester.tap(find.text('알림'));
    await tester.pumpAndSettle();
    expect(find.text('알림 확인하기'), findsWidgets);
    await tester.tap(find.byKey(const Key('alertConfirm0')));
    await tester.pumpAndSettle();
    expect(find.text('세탁기가 전부 돌아갔습니다'), findsWidgets);
    expect(find.text('확인 완료'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('마이페이지'));
    await tester.pumpAndSettle();
    expect(find.text('황지후'), findsOneWidget);
    expect(find.text('로그아웃'), findsOneWidget);

    await tester.tap(find.byTooltip('메뉴 열기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('설정'));
    await tester.pumpAndSettle();
    expect(find.text('방해 금지 시간'), findsOneWidget);
    expect(find.text('재알림'), findsOneWidget);

    await tester.tap(find.text('건조 완료 알림'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('재알림'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('5분 후'));
    await tester.pumpAndSettle();
    expect(find.text('5분 후'), findsOneWidget);
  });

  testWidgets('관리자는 건조기와 공지·문의 기능을 관리할 수 있다', (tester) async {
    await tester.pumpWidget(const JhyApp());

    await tester.enterText(find.byKey(const Key('loginId')), 'admin');
    await tester.enterText(find.byKey(const Key('loginPassword')), '1234');
    await tester.tap(find.byKey(const Key('loginButton')));
    await tester.pumpAndSettle();

    expect(find.text('건조기 현황'), findsOneWidget);
    await tester.tap(find.text('M8'));
    await tester.pumpAndSettle();

    expect(find.text('건조기 ID : 12937912'), findsOneWidget);
    expect(find.text('이용 불가 설정'), findsOneWidget);
    await tester.tap(find.byKey(const Key('adminAvailabilityButton')));
    await tester.pumpAndSettle();
    expect(find.text('재사용 가능 설정'), findsOneWidget);

    await tester.tap(find.byKey(const Key('adminMachineLogButton')));
    await tester.pumpAndSettle();
    expect(find.text('M - 8의 건조 로그'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('마이페이지'));
    await tester.pumpAndSettle();
    expect(find.text('admin'), findsOneWidget);
    expect(find.text('공지사항 작성'), findsOneWidget);

    await tester.tap(find.text('공지사항 작성'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('adminNoticeTitle')), '새 공지사항');
    await tester.enterText(
      find.byKey(const Key('adminNoticeBody')),
      '관리자가 작성한 공지 본문입니다.',
    );
    await tester.tap(find.byKey(const Key('adminSubmitNotice')));
    await tester.pumpAndSettle();
    expect(find.text('새 공지사항'), findsOneWidget);

    await tester.tap(find.text('문의 사항'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('딸기가 직장을 잃으면? 딸기 시럽'));
    await tester.pumpAndSettle();
    expect(find.text('NEOWIZ'), findsOneWidget);
  });

  testWidgets('일반 사용자 세탁실 탭과 스와이프는 같은 배치로 이동한다', (tester) async {
    await loginAsUser(tester);

    expect(activeMachine('M4'), findsOneWidget);
    expect(activeMachine('M9'), findsNothing);

    await tester.drag(
      find.byKey(const Key('roomPager')),
      const Offset(-320, 0),
    );
    await tester.pumpAndSettle();
    expect(activeMachine('M9'), findsOneWidget);
    expect(activeMachine('M4'), findsNothing);

    await tester.tap(find.byKey(const Key('roomTab2')));
    await tester.pumpAndSettle();
    expect(activeMachine('M4'), findsOneWidget);
    expect(activeMachine('M13'), findsNothing);

    await tester.drag(find.byKey(const Key('roomPager')), const Offset(320, 0));
    await tester.pumpAndSettle();
    expect(activeMachine('M9'), findsOneWidget);
    expect(activeMachine('M4'), findsNothing);
  });

  testWidgets('mock 일반 사용자도 로그인 후와 같은 홈과 방 전환을 사용한다', (tester) async {
    await tester.pumpWidget(const JhyApp(mockRoleOverride: 'user'));
    await tester.pumpAndSettle();

    expect(find.text('건조기 현황'), findsWidgets);
    expect(find.byKey(const Key('roomPager')), findsOneWidget);
    expect(activeMachine('M4'), findsOneWidget);
    expect(activeMachine('M9'), findsNothing);

    await tester.drag(
      find.byKey(const Key('roomPager')),
      const Offset(-320, 0),
    );
    await tester.pumpAndSettle();
    expect(activeMachine('M9'), findsOneWidget);
    expect(activeMachine('M4'), findsNothing);
  });

  testWidgets('건조기 상세는 지도 상태와 일치하고 알림 선택을 유지한다', (tester) async {
    await loginAsUser(tester);

    await tester.tap(find.text('M2').first);
    await tester.pumpAndSettle();
    expect(find.text('현재 상태 : 사용 중'), findsOneWidget);
    expect(find.bySemanticsLabel('즐겨찾기 추가'), findsOneWidget);
    expect(find.text('알림 해제하기'), findsOneWidget);
    await tester.tap(find.byKey(const Key('machineAlertButton')));
    await tester.pumpAndSettle();
    expect(find.text('알림 보내기'), findsOneWidget);

    await tester.tap(find.byTooltip('상세 닫기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('M2').first);
    await tester.pumpAndSettle();
    expect(find.text('알림 보내기'), findsOneWidget);

    await tester.tap(find.byTooltip('상세 닫기'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('roomTab2')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('M4'));
    await tester.pumpAndSettle();
    expect(find.text('현재 상태 : 사용 가능'), findsOneWidget);
    expect(find.text('알림 보내기'), findsNothing);

    await tester.tap(find.byTooltip('상세 닫기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('M9'));
    await tester.pumpAndSettle();
    expect(find.text('현재 상태 : 사용 불가'), findsOneWidget);
    expect(find.text('사용 불가'), findsWidgets);
  });

  testWidgets('즐겨찾기와 설정 변경은 다른 화면에도 반영된다', (tester) async {
    await loginAsUser(tester);

    await tester.tap(find.text('M4'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('즐겨찾기 추가'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('즐겨찾기 해제'), findsOneWidget);

    await tester.tap(find.byTooltip('상세 닫기'));
    await tester.tap(find.bySemanticsLabel('마이페이지'));
    await tester.pumpAndSettle();
    expect(find.text('A - 04'), findsOneWidget);

    await tester.tap(find.byTooltip('메뉴 열기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('설정'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('재알림'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('10분 후'));
    await tester.pumpAndSettle();
    expect(find.text('끝난 뒤 10분 후에 다시 알려드려요'), findsOneWidget);
  });

  testWidgets('회원가입은 입력 순서와 무관하게 다음 단계로 진행된다', (tester) async {
    await tester.pumpWidget(const JhyApp());
    await tester.tap(find.byKey(const Key('openSignup')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('signupRoom')), '1반 1번');
    await tester.enterText(find.byKey(const Key('signupGrade')), '1');
    await tester.pump();
    expect(
      tester
          .widget<TextFormField>(find.byKey(const Key('signupRoom')))
          .controller
          ?.text,
      '1반 1번',
    );
    expect(
      tester
          .widget<TextFormField>(find.byKey(const Key('signupGrade')))
          .controller
          ?.text,
      '1',
    );
    final firstNext = tester.widget<FilledButton>(
      find.descendant(
        of: find.byKey(const Key('signupNext')),
        matching: find.byType(FilledButton),
      ),
    );
    expect(firstNext.onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('signupNext')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('signupId')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('signupPassword')),
      'password1',
    );
    await tester.enterText(find.byKey(const Key('signupId')), 'student');
    await tester.pump();
    await tester.tap(find.byKey(const Key('signupNext')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('signupPhone')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('signupEmail')),
      'student@school.kr',
    );
    await tester.enterText(find.byKey(const Key('signupPhone')), '01012345678');
    await tester.pump();
    await tester.tap(find.byKey(const Key('signupNext')));
    await tester.pumpAndSettle();
    expect(find.text('가입이 완료됐어요'), findsOneWidget);
  });
}
