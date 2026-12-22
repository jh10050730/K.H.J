import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:jhy_flutter_app/core/api_client.dart';
import 'package:jhy_flutter_app/core/auth_repository.dart';
import 'package:jhy_flutter_app/core/models.dart';

const testUser = UserProfile(
  userId: 'u1',
  email: 'kim@dsm.hs.kr',
  name: '김예준',
  number: '2416',
  isAdmin: false,
);

const testAdmin = UserProfile(
  userId: 'a1',
  email: 'admin@dsm.hs.kr',
  name: '관리자',
  number: '1101',
  isAdmin: true,
);

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.profile = testUser});

  UserProfile profile;
  ApiException? loginError;
  ApiException? meError;
  ApiException? logoutError;
  ApiException? signupError;
  /// 학교 이메일이 아니어도 가입 인증번호를 받을 수 있는 관리자 이메일(서버의 ADMIN_EMAILS).
  Set<String> adminEmails = {};
  final List<String> calls = [];

  /// 로그인에 성공하면 true. [meError]는 로그인 전(쿠키 없음)에만 적용된다.
  bool loggedIn = false;

  /// true면 관리자처럼 로그인 2단계(이메일 인증번호)를 요구한다.
  bool requireLoginCode = false;
  String loginCode = '123456';
  List<String> codeEmails = const ['jh1*****@gmail.com', 'kim*****@gmail.com'];

  bool? lastRemember;
  bool forgotLocalSession = false;

  @override
  Future<void> forgetLocalSession() async {
    calls.add('forgetLocalSession');
    forgotLocalSession = true;
    loggedIn = false;
  }

  @override
  Future<LoginStart> login(
    String email,
    String password, {
    int? codeEmailIndex,
    bool remember = false,
  }) async {
    lastRemember = remember;
    calls.add(
      codeEmailIndex == null
          ? 'login:$email'
          : 'loginCode:$email:$codeEmailIndex',
    );
    final error = loginError;
    if (error != null) throw error;
    if (requireLoginCode) {
      return LoginStart(
        codeRequired: true,
        codeEmails: codeEmails,
        codeSent: codeEmailIndex != null,
      );
    }
    loggedIn = true;
    return const LoginStart();
  }

  @override
  Future<void> verifyLoginCode(
    String email,
    String code, {
    bool remember = false,
  }) async {
    lastRemember = remember;
    calls.add('verifyLoginCode:$email:$code');
    if (code != loginCode) {
      throw const ApiException('인증번호가 올바르지 않습니다. 다시 확인해 주세요.', status: 401);
    }
    loggedIn = true;
  }

  @override
  Future<UserProfile> me() async {
    calls.add('me');
    final error = meError;
    if (error != null && !loggedIn) throw error;
    return profile;
  }

  @override
  Future<void> logout() async {
    calls.add('logout');
    final error = logoutError;
    if (error != null) throw error;
  }

  @override
  Future<UserProfile> updateProfile({
    String? name,
    String? number,
    Gender? gender,
  }) async {
    calls.add(
      gender == null
          ? 'updateProfile:$name:$number'
          : 'updateProfile:$name:$number:${gender.api}',
    );
    // 서버와 같이: 이미 정한 성별은 바꿀 수 없다.
    if (gender != null && profile.gender != null && gender != profile.gender) {
      throw const ApiException('성별은 가입할 때 정한 뒤에는 바꿀 수 없습니다.', status: 409);
    }
    profile = UserProfile(
      userId: profile.userId,
      email: profile.email,
      name: name ?? profile.name,
      number: number ?? profile.number,
      isAdmin: profile.isAdmin,
      gender: gender ?? profile.gender,
    );
    return profile;
  }

  @override
  Future<void> sendSignupCode(String email) async {
    calls.add('sendSignupCode:$email');
    // 서버처럼: 학교 이메일이 아니면 관리자(ADMIN_EMAILS)만 받아 준다.
    if (!email.endsWith('@dsm.hs.kr') && !adminEmails.contains(email)) {
      throw const ApiException(
        '학교 이메일(@dsm.hs.kr)로만 이용할 수 있습니다.',
        status: 403,
      );
    }
    final error = signupError;
    if (error != null) throw error;
  }

  @override
  Future<void> verifySignupCode(String email, String code) async =>
      calls.add('verifySignupCode:$email:$code');

  @override
  Future<void> signup({
    required String email,
    required String name,
    required String number,
    required Gender gender,
    required String password,
  }) async => calls.add('signup:$email:$name:$number:${gender.api}');

  @override
  Future<void> forgotPassword({
    required String email,
    required String name,
    required String number,
  }) async {
    calls.add('forgotPassword:$email:$name:$number');
    final error = signupError;
    if (error != null) throw error;
  }

  @override
  Future<void> verifyForgotCode(String email, String code) async =>
      calls.add('verifyForgotCode:$email:$code');

  @override
  Future<void> changePasswordAuth(String current) async =>
      calls.add('changePasswordAuth');

  @override
  Future<void> changePassword(String next) async => calls.add('changePassword');
}

/// dio 요청을 가로채 정해진 JSON으로 답하는 어댑터.
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.handler);

  final FutureOr<ResponseBody> Function(RequestOptions options) handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonBody(Object body, [int status = 200]) =>
    ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json; charset=utf-8'],
      },
    );
