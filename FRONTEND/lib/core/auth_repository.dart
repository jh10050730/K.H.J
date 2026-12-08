import 'api_client.dart';
import 'models.dart';

/// 학년 1 + 반 1 + 번호 2자리 = 서버의 4자리 학번.
String studentNumber({
  required String grade,
  required String classroom,
  required String number,
}) => '$grade$classroom${number.padLeft(2, '0')}';

/// 로그인 요청 결과. 관리자는 [codeRequired]이고, 인증번호를 받을 이메일(일부 가림)을 고른다.
class LoginStart {
  const LoginStart({
    this.codeRequired = false,
    this.codeEmails = const [],
    this.codeSent = false,
  });

  factory LoginStart.fromJson(Object? json) {
    if (json is! Map) return const LoginStart();
    final emails = json['code_email_options'];
    return LoginStart(
      codeRequired: json['verification_required'] == true,
      codeEmails: emails is List ? [for (final e in emails) '$e'] : const [],
      codeSent: json['code_sent'] == true,
    );
  }

  final bool codeRequired;
  final List<String> codeEmails;
  final bool codeSent;
}

/// 로그인·가입·비밀번호·프로필처럼 계정에 관한 서버 기능.
abstract class AuthRepository {
  /// 로그인. 관리자는 세션 대신 [LoginStart.codeRequired]를 돌려준다.
  /// [codeEmailIndex]를 주면 그 순번의 이메일로 인증번호를 보낸다.
  /// [remember]면 자동 로그인(서버 세션 90일).
  Future<LoginStart> login(
    String email,
    String password, {
    int? codeEmailIndex,
    bool remember = false,
  });

  /// 관리자 로그인 2단계: 이메일로 받은 인증번호 확인.
  Future<void> verifyLoginCode(String email, String code, {bool remember = false});

  /// 서버에 묻지 않고 이 기기의 로그인 쿠키만 지운다(자동 로그인을 끈 채 앱을 다시 켰을 때).
  Future<void> forgetLocalSession();
  Future<UserProfile> me();
  Future<void> logout();
  Future<UserProfile> updateProfile({
    String? name,
    String? number,
    Gender? gender,
  });

  Future<void> sendSignupCode(String email);
  Future<void> verifySignupCode(String email, String code);
  Future<void> signup({
    required String email,
    required String name,
    required String number,
    required Gender gender,
    required String password,
  });

  Future<void> forgotPassword({
    required String email,
    required String name,
    required String number,
  });
  Future<void> verifyForgotCode(String email, String code);

  Future<void> changePasswordAuth(String current);
  Future<void> changePassword(String next);
}

class ApiAuthRepository implements AuthRepository {
  ApiAuthRepository(this.api);

  final ApiClient api;

  @override
  Future<LoginStart> login(
    String email,
    String password, {
    int? codeEmailIndex,
    bool remember = false,
  }) async => LoginStart.fromJson(
    await api.post<Object?>(
      '/api/v1/users/login',
      body: {
        'email': email,
        'password': password,
        'code_email_index': ?codeEmailIndex,
        'remember': remember,
      },
    ),
  );

  @override
  Future<void> verifyLoginCode(
    String email,
    String code, {
    bool remember = false,
  }) async {
    await api.post<Object?>(
      '/api/v1/users/login/verify',
      body: {'email': email, 'code': code, 'remember': remember},
    );
  }

  @override
  Future<void> forgetLocalSession() => api.clearCookies();

  @override
  Future<UserProfile> me() async => UserProfile.fromJson(
    await api.get<Map<String, dynamic>>('/api/v1/users/me'),
  );

  @override
  Future<void> logout() async {
    try {
      await api.post<Object?>('/api/v1/logout');
    } finally {
      await api.clearCookies();
    }
  }

  @override
  Future<UserProfile> updateProfile({
    String? name,
    String? number,
    Gender? gender,
  }) async => UserProfile.fromJson(
        await api.patch<Map<String, dynamic>>(
          '/api/v1/users/me',
          body: {'name': ?name, 'number': ?number, 'gender': ?gender?.api},
        ),
      );

  @override
  Future<void> sendSignupCode(String email) =>
      _result('/api/v1/signup/email', {'email': email});

  @override
  Future<void> verifySignupCode(String email, String code) =>
      _result('/api/v1/check/email_code', {'email': email, 'code': code});

  @override
  Future<void> signup({
    required String email,
    required String name,
    required String number,
    required Gender gender,
    required String password,
  }) => _result('/api/v1/users/signup', {
    'email': email,
    'name': name,
    'number': number,
    'gender': gender.api,
    'password': password,
    'password_confirm': password,
  });

  @override
  Future<void> forgotPassword({
    required String email,
    required String name,
    required String number,
  }) => _result('/api/v1/forget/password', {
    'email': email,
    'name': name,
    'number': number,
  });

  @override
  Future<void> verifyForgotCode(String email, String code) => _result(
    '/api/v1/forget/check/email_code',
    {'email': email, 'code': code},
  );

  @override
  Future<void> changePasswordAuth(String current) =>
      _result('/api/v1/change/password_auth', {'password': current});

  @override
  Future<void> changePassword(String next) => _result('/api/v1/change/password', {
    'password': next,
    'password_confirm': next,
  });

  /// 이전 인증번호 확인 응답의 `massage` 키도 지원한다.
  Future<void> _result(String path, Map<String, Object?> body) async {
    final json = await api.post<Map<String, dynamic>>(path, body: body);
    if (json['success'] == false) {
      final message =
          (json['message'] ?? json['massage'] ?? '요청을 처리하지 못했어요.') as String;
      throw ApiException(_codeMessages[message] ?? message);
    }
  }

  /// 인증번호 확인 API의 짧은 문구를 무엇을 하면 되는지 알려 주는 문장으로 바꾼다.
  static const _codeMessages = {
    '인증 실패': '인증번호가 맞지 않아요. 계속 안 되면 재전송해 주세요.',
    '시간 초과': '인증 시간이 만료됐어요. 다시 요청해 주세요.',
    '이메일이 옳지 않습니다.': '이 이메일로 받은 인증번호가 없어요. 인증번호를 다시 받아 주세요.',
  };
}
