import 'api_client.dart';
import 'models.dart';

/// 학년 1 + 반 1 + 번호 2자리 = 서버의 4자리 학번.
String studentNumber({
  required String grade,
  required String classroom,
  required String number,
}) => '$grade$classroom${number.padLeft(2, '0')}';

/// 로그인·가입·비밀번호·프로필처럼 계정에 관한 서버 기능.
abstract class AuthRepository {
  Future<void> login(String email, String password);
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
  Future<void> login(String email, String password) async {
    await api.post<Object?>(
      '/api/v1/users/login',
      body: {'email': email, 'password': password},
    );
  }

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
      throw ApiException(
        (json['message'] ?? json['massage'] ?? '요청을 처리하지 못했어요.') as String,
      );
    }
  }
}
