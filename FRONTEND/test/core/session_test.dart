import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/core/api_client.dart';
import 'package:jhy_flutter_app/core/live_app_state.dart';
import 'package:jhy_flutter_app/core/session.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_auth.dart';
import '../support/fake_repository.dart';

Future<(Session, FakeAuthRepository, LiveAppState, FakeRepository)> _make({
  FakeAuthRepository? auth,
  Map<String, Object> prefs = const {},
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final storage = await SharedPreferences.getInstance();
  final repo = FakeRepository();
  final state = LiveAppState(
    repo: repo,
    prefs: storage,
    deviceIds: const {'0:1': 'demo-01'},
  );
  final a = auth ?? FakeAuthRepository();
  return (Session(auth: a, state: state), a, state, repo);
}

void main() {
  test('로그인 성공: 프로필을 읽어 오고 상태에 이름·이메일을 넣는다', () async {
    final (session, auth, state, _) = await _make();
    final error = await session.login('kim@dsm.hs.kr', 'password1');
    expect(error, isNull);
    expect(auth.calls, ['login:kim@dsm.hs.kr', 'me']);
    expect(session.user!.name, '김예준');
    expect(session.isAdmin, false);
    expect(state.profileName, '김예준');
    expect(state.profileEmail, 'kim@dsm.hs.kr');
  });

  test('관리자 계정은 isAdmin이 true', () async {
    final (session, _, _, _) = await _make(
      auth: FakeAuthRepository(profile: testAdmin),
    );
    await session.login('admin@dsm.hs.kr', 'password1');
    expect(session.isAdmin, true);
  });

  test('로그인 401: 서버 메시지를 돌려주고 로그인되지 않는다', () async {
    final (session, auth, _, _) = await _make();
    auth.loginError = const ApiException(
      '아이디 또는 비밀번호가 올바르지 않습니다.',
      status: 401,
    );
    final error = await session.login('kim@dsm.hs.kr', 'wrong');
    expect(error, '아이디 또는 비밀번호가 올바르지 않습니다.');
    expect(session.user, isNull);
  });

  test('로그인 잠금(429) 메시지도 그대로 돌려준다', () async {
    final (session, auth, _, _) = await _make();
    auth.loginError = const ApiException(
      '비밀번호를 10회 이상 잘못 입력해 로그인이 잠겼습니다. 10분 후 다시 시도해 주세요.',
      status: 429,
    );
    final error = await session.login('kim@dsm.hs.kr', 'wrong');
    expect(error, contains('10분 후'));
  });

  test('로그인 중 네트워크 오류도 메시지로 돌려준다', () async {
    final (session, auth, _, _) = await _make();
    auth.loginError = const ApiException('서버와 통신에 실패했어요.', network: true);
    expect(await session.login('a@b.c', 'x'), '서버와 통신에 실패했어요.');
  });

  test('restore: 쿠키가 유효하면 로그인 상태, 401이면 로그아웃 상태', () async {
    final (session, auth, _, _) = await _make();
    await session.restore();
    expect(session.user, isNotNull);
    expect(session.restoring, false);

    final (second, auth2, _, _) = await _make();
    auth2.meError = const ApiException('만료', status: 401);
    await second.restore();
    expect(second.user, isNull);
    expect(second.restoring, false);
    expect(auth.calls, ['me']);
  });

  test('restore 중 네트워크 오류면 멈추지 않고 다시 시도할 수 있게 한다', () async {
    final (session, auth, _, _) = await _make();
    auth.meError = const ApiException('통신 실패', network: true);
    await session.restore();
    expect(session.user, isNull);
    expect(session.restoring, false);
    // 쿠키는 유효할 수 있으니 로그인 화면 대신 로딩 화면에서 다시 시도한다.
    expect(session.restoreError, '통신 실패');

    auth.meError = null;
    await session.retryRestore();
    expect(session.restoreError, isNull);
    expect(session.user, isNotNull);
  });

  test('restore 실패 후 로그인 화면으로 넘어갈 수 있다', () async {
    final (session, auth, _, _) = await _make();
    auth.meError = const ApiException('서버 오류', status: 502);
    await session.restore();
    expect(session.restoreError, isNotNull);
    session.skipRestore();
    expect(session.restoreError, isNull);
    expect(session.user, isNull);
  });

  test('복원 중 401을 받으면 기기에 남은 이전 계정 구독을 지운다', () async {
    final (session, auth, state, _) = await _make(
      prefs: {
        'notificationOwner': 'previous-user',
        'subscribedIds': ['demo-01'],
      },
    );
    expect(state.alerts, isNotEmpty);
    auth.meError = const ApiException('만료', status: 401);
    await session.restore();
    expect(session.user, isNull);
    expect(state.alerts, isEmpty);
    expect(state.prefs.containsKey('subscribedIds'), isFalse);
  });

  test('복원에 실패한 뒤 다른 계정으로 로그인하면 이전 구독을 지운다', () async {
    final (session, auth, state, _) = await _make(
      prefs: {
        'notificationOwner': 'previous-user',
        'subscribedIds': ['demo-01'],
      },
    );
    auth.meError = const ApiException('오프라인', network: true);
    await session.restore();
    expect(state.alerts, isNotEmpty);
    auth.meError = null;
    await session.login('new@example.test', 'password1');
    expect(session.user, isNotNull);
    expect(state.alerts, isEmpty);
  });

  test('로그아웃: 훅 → 서버 로그아웃 순서, 사용자 데이터 정리', () async {
    final (session, auth, state, _) = await _make();
    await session.login('kim@dsm.hs.kr', 'password1');
    state.setProfile(name: '김예준', email: 'kim@dsm.hs.kr');
    final order = <String>[];
    session.beforeLogout = () async => order.add('hook');
    auth.calls.clear();
    await session.logout();
    expect(order, ['hook']);
    expect(auth.calls, ['logout']);
    expect(session.user, isNull);
    expect(state.profileName, '');
  });

  test('서버 로그아웃이 실패해도 기기에서는 로그아웃된다', () async {
    final (session, auth, _, _) = await _make();
    await session.login('kim@dsm.hs.kr', 'password1');
    auth.logoutError = const ApiException('통신 실패', network: true);
    await session.logout();
    expect(session.user, isNull);
  });

  test('세션 만료(expire)는 사용자 정보를 지운다', () async {
    final (session, _, _, _) = await _make();
    await session.login('kim@dsm.hs.kr', 'password1');
    session.expire();
    expect(session.user, isNull);
  });

  test('프로필 수정은 서버 결과로 상태를 갱신한다', () async {
    final (session, _, state, _) = await _make();
    await session.login('kim@dsm.hs.kr', 'password1');
    final error = await session.updateProfile(name: '새이름');
    expect(error, isNull);
    expect(session.user!.name, '새이름');
    expect(state.profileName, '새이름');
  });
}
