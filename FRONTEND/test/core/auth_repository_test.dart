import 'dart:io';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/core/api_client.dart';
import 'package:jhy_flutter_app/core/auth_repository.dart';
import 'package:jhy_flutter_app/core/models.dart';

import '../support/fake_auth.dart';

(ApiAuthRepository, FakeAdapter) _make(
  ResponseBody Function(RequestOptions) handler,
) {
  final adapter = FakeAdapter(handler);
  final api = ApiClient(
    dio: Dio()..httpClientAdapter = adapter,
    jar: CookieJar(),
  );
  return (ApiAuthRepository(api), adapter);
}

void main() {
  test('서버 로그아웃 실패 후에도 영속 쿠키가 지워진다', () async {
    final dir = await Directory.systemTemp.createTemp('jhy-logout-test-');
    addTearDown(() => dir.delete(recursive: true));
    final uri = Uri.parse(kBaseUrl);
    final jar = PersistCookieJar(storage: FileStorage(dir.path));
    await jar.saveFromResponse(uri, [Cookie('session', 'test-session')]);
    final dio = Dio()
      ..httpClientAdapter = FakeAdapter((options) {
        expect(options.headers['cookie'], 'session=test-session');
        throw DioException.connectionError(
          requestOptions: options,
          reason: 'offline',
        );
      });
    final repo = ApiAuthRepository(ApiClient(dio: dio, jar: jar));
    await expectLater(repo.logout(), throwsA(isA<ApiException>()));
    final restartedJar = PersistCookieJar(storage: FileStorage(dir.path));
    expect(await restartedJar.loadForRequest(uri), isEmpty);
  });

  test('로그인은 이메일·비밀번호를 JSON으로 보낸다', () async {
    final (repo, adapter) = _make(
      (_) => jsonBody({'message': '로그인 성공', 'is_admin': false}),
    );
    await repo.login('kim@dsm.hs.kr', 'password1');
    final request = adapter.requests.single;
    expect(request.path, '/api/v1/users/login');
    expect(request.data, {
      'email': 'kim@dsm.hs.kr',
      'password': 'password1',
      'remember': false,
    });
  });

  test('me()는 프로필을 파싱한다', () async {
    final (repo, _) = _make(
      (_) => jsonBody({
        'user_id': 'u',
        'email': 'a@dsm.hs.kr',
        'name': '김',
        'number': '2416',
        'is_admin': true,
      }),
    );
    final user = await repo.me();
    expect(user.isAdmin, true);
    expect(user.number, '2416');
  });

  test('이전 이메일 인증 응답의 massage도 처리한다', () async {
    final (repo, _) = _make(
      (_) => jsonBody({'success': false, 'massage': '인증번호가 올바르지 않습니다.'}),
    );
    await expectLater(
      repo.verifySignupCode('a@dsm.hs.kr', '123456'),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          '인증번호가 올바르지 않습니다.',
        ),
      ),
    );
  });

  test('두 이메일 인증 경로 모두 message를 우선한다', () async {
    final (repo, _) = _make(
      (_) => jsonBody({
        'success': false,
        'message': '새 응답',
        'massage': '이전 응답',
      }),
    );
    for (final verify in [repo.verifySignupCode, repo.verifyForgotCode]) {
      await expectLater(
        verify('a@dsm.hs.kr', '123456'),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', '새 응답')),
      );
    }
  });

  test('인증번호 확인 성공은 예외 없이 끝난다', () async {
    final (repo, adapter) = _make(
      (_) => jsonBody({'success': true, 'massage': '인증 완료'}),
    );
    await repo.verifyForgotCode('a@dsm.hs.kr', '123456');
    expect(adapter.requests.single.path, '/api/v1/forget/check/email_code');
    expect(adapter.requests.single.data, {
      'email': 'a@dsm.hs.kr',
      'code': '123456',
    });
  });

  test('인증번호 발송이 success:false면 서버 메시지로 예외', () async {
    final (repo, _) = _make(
      (_) => jsonBody({'success': false, 'message': '이미 가입된 이메일입니다.'}),
    );
    await expectLater(
      repo.sendSignupCode('a@dsm.hs.kr'),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          '이미 가입된 이메일입니다.',
        ),
      ),
    );
  });

  test('가입은 이메일·이름·학번·성별·비밀번호를 보낸다', () async {
    final (repo, adapter) = _make(
      (_) => jsonBody({'success': true, 'message': '가입 완료'}),
    );
    await repo.signup(
      email: 'a@dsm.hs.kr',
      name: '김',
      number: '2416',
      gender: Gender.female,
      password: 'password1',
    );
    expect(adapter.requests.single.data, {
      'email': 'a@dsm.hs.kr',
      'name': '김',
      'number': '2416',
      'gender': 'female',
      'password': 'password1',
      'password_confirm': 'password1',
    });
  });

  test('비밀번호 변경은 새 비밀번호와 확인값을 보낸다', () async {
    final (repo, adapter) = _make(
      (_) => jsonBody({'success': true, 'message': '변경 완료'}),
    );
    await repo.changePassword('newpassword1');
    expect(adapter.requests.single.path, '/api/v1/change/password');
    expect(adapter.requests.single.data, {
      'password': 'newpassword1',
      'password_confirm': 'newpassword1',
    });
  });

  test('프로필 수정은 바꿀 값만 보낸다', () async {
    final (repo, adapter) = _make(
      (_) => jsonBody({
        'user_id': 'u',
        'email': 'a@dsm.hs.kr',
        'name': '새이름',
        'number': '2416',
        'is_admin': false,
      }),
    );
    final user = await repo.updateProfile(name: '새이름');
    expect(adapter.requests.single.method, 'PATCH');
    expect(adapter.requests.single.data, {'name': '새이름'});
    expect(user.name, '새이름');
  });

  group('학번 조합', () {
    test('학년 1 + 반 1 + 번호 2자리', () {
      expect(studentNumber(grade: '2', classroom: '4', number: '16'), '2416');
      expect(studentNumber(grade: '1', classroom: '3', number: '5'), '1305');
    });
  });
}
