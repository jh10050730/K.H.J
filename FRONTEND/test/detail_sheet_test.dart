import 'dart:math' as math;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/widgets.dart';
import 'package:jhy_flutter_app/app_theme.dart';
import 'package:jhy_flutter_app/core/api_client.dart';
import 'package:jhy_flutter_app/core/live_app_state.dart';
import 'package:jhy_flutter_app/screens/home_screen.dart';

import 'support/fake_repository.dart';
import 'support/test_app.dart';

void main() {
  final title = find.byKey(const Key('machineDetailTitle'));
  final report = find.byKey(const Key('machineReportButton'));
  final reason = find.byKey(const Key('reportReasonField'));
  final confirm = find.byKey(const Key('reportConfirmButton'));
  final next = find.widgetWithText(FilledButton, '다음');
  final favorite = find.byKey(const Key('machineFavoriteButton'));
  const dryer = DryerRef(0, 1);

  Future<TestApp> openDetail(
    WidgetTester tester, {
    FakeRepository? repo,
  }) async {
    final app = await makeApp(repo: repo);
    addTearDown(app.services.dispose);
    await app.state.refresh();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildJhyTheme(Brightness.dark),
        home: Scaffold(
          body: SizedBox.expand(
            child: HomeScreen(openDrawer: () {}, userState: app.state),
          ),
        ),
      ),
    );
    await tester.tap(find.text('M1'));
    await tester.pumpAndSettle();
    expect(title, findsOneWidget);
    return app;
  }

  Future<void> openReport(WidgetTester tester) async {
    await tester.tap(report);
    await tester.pumpAndSettle();
    expect(find.text('고장 신고'), findsOneWidget);
    expect(find.text('M - 1 · 남자 세탁실 1'), findsOneWidget);
  }

  Future<void> enterReason(WidgetTester tester, String text) async {
    await tester.enterText(reason, text);
    await tester.pumpAndSettle();
  }

  testWidgets('지도 탭으로 시트를 닫고 다른 건조기를 열 수 있다', (tester) async {
    await openDetail(tester);
    // 시트 바깥(어두운 막)을 누르면 닫힌다.
    final sheet = tester.getRect(
      find.ancestor(of: title, matching: find.byType(BackdropFilter)),
    );
    await tester.tapAt(Offset(sheet.center.dx, sheet.top - 12));
    await tester.pumpAndSettle();
    expect(title, findsNothing);

    await tester.tap(find.text('M2'));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(title).data, 'M - 2');
  });

  for (final size in [const Size(393, 852), const Size(360, 640)]) {
    testWidgets('${size.width}×${size.height} 상세 시트의 터치를 구분한다', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      final app = await openApp(tester);
      try {
        await tester.tap(find.text('M1'));
        await tester.pumpAndSettle();
        final activeFloor = find.byKey(const Key('activeFloor1'));
        final rearFloor = find.byKey(const Key('rearFloor'));
        final sheet = find.ancestor(
          of: title,
          matching: find.byType(BackdropFilter),
        );
        final sheetRect = tester.getRect(sheet);
        final rearRect = tester.getRect(rearFloor);
        final star = tester.getCenter(favorite);
        // 반응형: 좁은 폰에서도 누르는 영역은 52를 유지한다.
        expect(tester.getRect(favorite).width, 52);
        expect(sheetRect.contains(star), isTrue);
        expect(app.state.isFavorite(dryer), isFalse);

        await tester.tap(favorite);
        await tester.pumpAndSettle();
        expect(tester.widget<Text>(title).data, 'M - 1');
        expect(activeFloor, findsOneWidget);
        expect(find.byIcon(Icons.star_rounded), findsOneWidget);
        expect(app.state.isFavorite(dryer), isTrue);

        // 시트 안에서 버튼이 없는 지점(위 줄 가운데)은 눌러도 시트가 그대로다.
        final blank = Offset(sheetRect.center.dx, sheetRect.top + 44);
        await tester.tapAt(blank);
        await tester.pumpAndSettle();
        expect(title, findsOneWidget);
        expect(activeFloor, findsOneWidget);

        await openReport(tester);
        expect(title, findsOneWidget);
        expect(activeFloor, findsOneWidget);
        Navigator.of(tester.element(reason)).pop();
        await tester.pumpAndSettle();
        expect(title, findsOneWidget);

        // 시트 바깥(지도 위의 어두운 막)을 누르면 시트만 닫히고 건조기는 새로 고르지 않는다.
        final outside = Offset(
          math.min(rearRect.right - 8, sheetRect.right - 8),
          sheetRect.top - 12,
        );
        expect(sheetRect.contains(outside), isFalse);
        await tester.tapAt(outside);
        await tester.pumpAndSettle();
        expect(title, findsNothing);
        expect(activeFloor, findsOneWidget);

        // 그 자리가 뒤쪽 층 카드였다면, 시트가 닫힌 뒤 같은 좌표는 실제로 층을 바꾼다.
        if (rearRect.contains(outside)) {
          await tester.tapAt(outside);
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('activeFloor2')), findsOneWidget);
        }
      } finally {
        await closeApp(tester, app);
      }
    });
  }

  testWidgets('신고 내용이 비었거나 공백뿐이면 다음 단계로 갈 수 없다', (tester) async {
    final app = await openDetail(tester);
    await openReport(tester);
    expect(tester.widget<TextField>(reason).maxLength, 200);
    expect(tester.widget<FilledButton>(next).onPressed, isNull);
    await enterReason(tester, '  \n ');
    expect(tester.widget<FilledButton>(next).onPressed, isNull);
    expect(app.repo.inquiries, isEmpty);
  });

  testWidgets('신고 내용은 확인 후 제출할 때만 서버에 전달된다', (tester) async {
    final app = await openDetail(tester);
    await openReport(tester);
    await enterReason(tester, '작동이 멈췄어요.');
    expect(app.repo.inquiries, isEmpty);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(find.text('이대로 신고할까요?'), findsOneWidget);
    expect(find.text('작동이 멈췄어요.'), findsOneWidget);
    expect(app.repo.inquiries, isEmpty);

    await tester.tap(find.text('수정'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(reason).controller?.text, '작동이 멈췄어요.');
    await enterReason(tester, '작동 중에 멈췄어요.');
    await tester.tap(next);
    await tester.pumpAndSettle();
    await tester.tap(confirm);
    await tester.pumpAndSettle();

    expect(app.repo.inquiries.single['device_id'], 'demo-01');
    expect(
      app.repo.inquiries.single['content'],
      '남자 세탁실 1 M-1 건조기 고장 신고: 작동 중에 멈췄어요.',
    );
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('고장 신고가 접수됐어요.'), findsOneWidget);
    expect(find.text('신고 완료'), findsOneWidget);
    expect(tester.widget<OutlinedButton>(report).onPressed, isNull);
  });

  testWidgets('신고 요청 중에는 중복 제출을 막고 실패 시 확인 팝업을 유지한다', (tester) async {
    final repo = _DelayedRepository();
    final app = await openDetail(tester, repo: repo);
    await openReport(tester);
    await enterReason(tester, '버튼이 동작하지 않아요.');
    await tester.tap(next);
    await tester.pumpAndSettle();
    await tester.tap(confirm);
    await tester.pump();

    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(confirm);
    expect(repo.inquiries, hasLength(1));
    repo.inquiryResponse.completeError(const ApiException('서버에서 접수를 거절했어요.'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text(keepWords('서버에서 접수를 거절했어요.')), findsOneWidget);
    expect(find.text('버튼이 동작하지 않아요.'), findsOneWidget);
    expect(tester.widget<FilledButton>(confirm).onPressed, isNotNull);
    expect(app.state.isReported(dryer), isFalse);
  });

  testWidgets('별은 서버 응답 전에 채워지고 연타해도 한 번만 저장한다', (tester) async {
    final repo = _DelayedRepository();
    final app = await openDetail(tester, repo: repo);
    expect(tester.getSize(favorite), const Size(52, 52));
    await tester.tap(favorite);
    await tester.pump();
    expect(find.byIcon(Icons.star_rounded), findsOneWidget);
    expect(app.state.isFavorite(dryer), isTrue);
    await tester.tap(favorite);
    await tester.pump();
    expect(repo.favoriteAdded, ['demo-01']);
    expect(repo.favoriteRemoved, isEmpty);
    repo.favoriteResponse.complete();
    await tester.pumpAndSettle();
    expect(app.state.isFavorite(dryer), isTrue);
  });

  testWidgets('즐겨찾기 저장 실패 시 별과 상태를 되돌린다', (tester) async {
    final repo = _DelayedRepository();
    final app = await openDetail(tester, repo: repo);
    await tester.tap(favorite);
    await tester.pump();
    expect(find.byIcon(Icons.star_rounded), findsOneWidget);
    repo.favoriteResponse.completeError(const ApiException('즐겨찾기를 저장하지 못했어요.'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.star_outline_rounded), findsOneWidget);
    expect(find.text('즐겨찾기를 저장하지 못했어요.'), findsOneWidget);
    expect(app.state.isFavorite(dryer), isFalse);
  });
}

class _DelayedRepository extends FakeRepository {
  _DelayedRepository() {
    deviceList = [device('demo-01')];
  }

  final favoriteResponse = Completer<void>();
  final inquiryResponse = Completer<void>();

  @override
  Future<void> addFavorite(String deviceId) async {
    await super.addFavorite(deviceId);
    await favoriteResponse.future;
  }

  @override
  Future<void> createInquiry({
    required String errorType,
    required String content,
    String? deviceId,
    String? title,
  }) async {
    await super.createInquiry(
      errorType: errorType,
      content: content,
      deviceId: deviceId,
      title: title,
    );
    await inquiryResponse.future;
  }
}
