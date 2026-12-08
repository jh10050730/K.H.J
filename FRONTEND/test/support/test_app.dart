import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/core/api_client.dart';
import 'package:jhy_flutter_app/core/app_services.dart';
import 'package:jhy_flutter_app/core/live_app_state.dart';
import 'package:jhy_flutter_app/core/session.dart';
import 'package:jhy_flutter_app/main.dart';
import 'package:jhy_flutter_app/widgets.dart' show keepWords;
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_admin.dart';
import 'fake_auth.dart';
import 'fake_repository.dart';

/// 테스트용 지도 대응표: 남자 세탁실 1의 M1·M2, 여자 세탁실의 M4.
const testDeviceIds = {'0:1': 'demo-01', '0:2': 'dryer-02', '2:4': 'dryer-24'};

class TestApp {
  TestApp(this.services, this.repo, this.auth, this.admin);

  final AppServices services;
  final FakeRepository repo;
  final FakeAuthRepository auth;
  final FakeAdminRepository admin;

  LiveAppState get state => services.state;
}

Future<TestApp> makeApp({
  FakeAuthRepository? auth,
  FakeRepository? repo,
  FakeAdminRepository? admin,
  bool loggedOut = false,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final fakeRepo =
      repo ??
      (FakeRepository()
        ..deviceList = [
          device('demo-01'),
          device('dryer-02', state: 'not_used', available: true),
          device('dryer-24', state: 'unavailable', unavailable: true),
        ]);
  final fakeAuth = auth ?? FakeAuthRepository();
  final fakeAdmin = admin ?? FakeAdminRepository();
  if (loggedOut) {
    fakeAuth.meError = const ApiException('유효하지 않거나 만료된 세션입니다.', status: 401);
  }
  final state = LiveAppState(
    repo: fakeRepo,
    prefs: prefs,
    deviceIds: testDeviceIds,
  );
  final services = AppServices(
    repo: fakeRepo,
    auth: fakeAuth,
    admin: fakeAdmin,
    state: state,
    session: Session(auth: fakeAuth, state: state),
  );
  return TestApp(services, fakeRepo, fakeAuth, fakeAdmin);
}

/// 단어 단위로 줄바꿈해 보여 주는 글자(공지·알림 제목과 본문, 화면 설명)를 찾는다.
Finder shown(String text) => find.text(keepWords(text));

/// 저장된 쿠키로 복원한 뒤 앱을 띄운다.
Future<TestApp> openApp(
  WidgetTester tester, {
  FakeAuthRepository? auth,
  FakeRepository? repo,
  FakeAdminRepository? admin,
  bool loggedOut = false,
}) async {
  final app = await makeApp(
    auth: auth,
    repo: repo,
    admin: admin,
    loggedOut: loggedOut,
  );
  await app.services.session.restore();
  await tester.pumpWidget(JhyApp(services: app.services));
  await tester.pumpAndSettle();
  return app;
}

/// 화면을 내리고 타이머를 정리한다(배너 타이머가 남으면 테스트가 실패한다).
Future<void> closeApp(WidgetTester tester, TestApp app) async {
  await tester.pumpWidget(const SizedBox());
  app.services.dispose();
}
