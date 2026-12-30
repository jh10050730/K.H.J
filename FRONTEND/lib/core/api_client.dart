import 'dart:async';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';

/// 서버 주소(Render). 로컬 백엔드로 시험할 때는
/// `flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000`(에뮬레이터 → PC)처럼 바꾼다.
const kBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://khj-backend.onrender.com',
);

/// Render 무료 서버는 15분 동안 요청이 없으면 잠들고, 깨는 데 30~60초 걸린다.
const kRequestTimeout = Duration(seconds: 70);

class ApiException implements Exception {
  const ApiException(this.message, {this.status, this.network = false});

  final String message;
  final int? status;

  /// 서버에 닿지 못했다(연결 실패·시간 초과).
  final bool network;

  bool get unauthorized => status == 401;

  @override
  String toString() => 'ApiException($status, $message)';
}

class ApiClient {
  ApiClient({Dio? dio, CookieJar? jar, String baseUrl = kBaseUrl})
    : dio = dio ?? Dio(),
      _jar = jar ?? CookieJar() {
    this.dio.options
      ..baseUrl = baseUrl
      ..connectTimeout = kRequestTimeout
      ..receiveTimeout = kRequestTimeout
      ..sendTimeout = kRequestTimeout;
    this.dio.interceptors.add(CookieManager(_jar));
  }

  final Dio dio;
  final CookieJar _jar;

  Future<void> clearCookies() => _jar.deleteAll();

  /// 로그인한 사용자가 바뀔 때마다 올린다. 이전 사용자 요청의 늦은 401이
  /// 새로 로그인한 세션을 끊지 않도록, 요청을 시작한 시점의 값과 비교한다.
  int sessionEpoch = 0;

  /// 로그인한 뒤 세션이 만료(401)되면 알린다. 로그인 요청의 401은 제외.
  final StreamController<void> unauthorizedEvents =
      StreamController<void>.broadcast();

  Future<T> get<T>(String path, {Map<String, dynamic>? query}) =>
      _send<T>('GET', path, query: query);

  Future<T> post<T>(String path, {Object? body}) =>
      _send<T>('POST', path, body: body);

  Future<T> patch<T>(String path, {Object? body}) =>
      _send<T>('PATCH', path, body: body);

  Future<T> delete<T>(String path, {Object? body}) =>
      _send<T>('DELETE', path, body: body);

  /// 파일(사진 등)을 요청 본문 그대로 PUT한다.
  Future<T> putBytes<T>(String path, List<int> bytes, String contentType) =>
      _send<T>('PUT', path, body: bytes, contentType: contentType);

  Future<T> _send<T>(
    String method,
    String path, {
    Object? body,
    Map<String, dynamic>? query,
    String? contentType,
  }) async {
    final epoch = sessionEpoch;
    try {
      final response = await dio.request<Object?>(
        path,
        data: body,
        queryParameters: query,
        options: Options(method: method, contentType: contentType),
      );
      final data = response.data;
      if (data is! T) {
        throw const ApiException('서버 응답을 이해하지 못했어요. 잠시 후 다시 시도해 주세요.');
      }
      return data;
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      if (status == 401 &&
          path != '/api/v1/users/login' &&
          epoch == sessionEpoch) {
        unauthorizedEvents.add(null);
      }
      throw _toException(error);
    }
  }

  ApiException _toException(DioException error) {
    final response = error.response;
    if (response == null) {
      final timedOut =
          error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.sendTimeout;
      return ApiException(
        timedOut
            ? '서버 응답이 늦어요. 잠시 후 다시 시도해 주세요.'
            : '서버와 통신에 실패했어요. 인터넷 연결을 확인해 주세요.',
        network: true,
      );
    }
    final status = response.statusCode;
    // 서버가 다시 시작되거나 배포 중이면 프록시(Cloudflare 등)가 502/503 HTML을 준다.
    if (status != null && status >= 500 && _detail(response.data) == null) {
      return ApiException('서버가 잠시 응답하지 못했어요. 잠시 후 다시 시도해 주세요.', status: status);
    }
    final fallback = '요청을 처리하지 못했어요. ($status)';
    final message = _detail(response.data);
    return ApiException(
      message == null || !_hasKorean(message) ? fallback : message,
      status: status,
    );
  }

  static final _hangul = RegExp('[가-힣]');

  static bool _hasKorean(String text) => _hangul.hasMatch(text);

  /// 서버 문구를 사용자에게 보일 한국어로 바꾼다. 영어뿐이면 null.
  String? _detail(Object? data) {
    if (data is! Map) return null;
    final detail = data['detail'];
    if (detail is String) return detail;
    if (detail is List && detail.isNotEmpty) {
      final first = detail.first;
      if (first is Map) return _validationMessage(first);
    }
    return null;
  }

  /// FastAPI(pydantic) 입력 검증 오류(422) 한 건을 한국어로 바꾼다.
  String _validationMessage(Map<dynamic, dynamic> error) {
    final msg = error['msg'] is String ? error['msg'] as String : '';
    if (_hasKorean(msg)) return msg;
    final loc = error['loc'];
    final field = loc is List && loc.isNotEmpty ? '${loc.last}' : '';
    final lower = msg.toLowerCase();
    if (lower.contains('email')) return '이메일 형식이 올바르지 않아요.';
    if (field == 'number') return '학번은 숫자 4자리로 입력해 주세요.';
    if (field.startsWith('password') &&
        (lower.contains('at least') || lower.contains('short'))) {
      return '비밀번호가 너무 짧아요.';
    }
    if (lower.contains('field required') || error['type'] == 'missing') {
      return '필요한 항목이 비어 있어요.';
    }
    return '입력한 내용을 다시 확인해 주세요.';
  }
}
