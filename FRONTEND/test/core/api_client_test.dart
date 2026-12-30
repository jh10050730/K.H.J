import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/core/api_client.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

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

ResponseBody _json(Object body, int status) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: ['application/json; charset=utf-8'],
  },
);

ApiClient _client(_FakeAdapter adapter) {
  final dio = Dio()..httpClientAdapter = adapter;
  return ApiClient(dio: dio, jar: CookieJar());
}

void main() {
  test('기본 요청 제한 시간은 70초다(Render 깨우기)', () {
    final client = ApiClient(jar: CookieJar());
    expect(client.dio.options.connectTimeout, const Duration(seconds: 70));
    expect(client.dio.options.receiveTimeout, const Duration(seconds: 70));
    expect(client.dio.options.baseUrl, kBaseUrl);
  });

  test('성공 응답은 JSON을 그대로 돌려준다', () async {
    final client = _client(_FakeAdapter((_) => _json({'status': 'ok'}, 200)));
    final body = await client.get<Map<String, dynamic>>('/health');
    expect(body['status'], 'ok');
  });

  test('401은 unauthorized 예외이고 unauthorizedEvents로 알린다', () async {
    final client = _client(
      _FakeAdapter((_) => _json({'detail': '유효하지 않거나 만료된 세션입니다.'}, 401)),
    );
    var events = 0;
    client.unauthorizedEvents.stream.listen((_) => events++);
    await expectLater(
      client.get<Map<String, dynamic>>('/api/v1/users/me'),
      throwsA(
        isA<ApiException>()
            .having((e) => e.unauthorized, 'unauthorized', true)
            .having((e) => e.message, 'message', '유효하지 않거나 만료된 세션입니다.'),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(events, 1);
  });

  test('로그인 401은 세션 만료 이벤트를 내지 않는다(잘못된 비밀번호일 뿐)', () async {
    final client = _client(
      _FakeAdapter((_) => _json({'detail': '아이디 또는 비밀번호가 올바르지 않습니다.'}, 401)),
    );
    var events = 0;
    client.unauthorizedEvents.stream.listen((_) => events++);
    await expectLater(
      client.post<Map<String, dynamic>>(
        '/api/v1/users/login',
        body: {'email': 'a@b.c', 'password': 'x'},
      ),
      throwsA(isA<ApiException>()),
    );
    await Future<void>.delayed(Duration.zero);
    expect(events, 0);
  });

  test('서버 detail 문자열을 message로 쓴다', () async {
    final client = _client(
      _FakeAdapter((_) => _json({'detail': '장치가 존재하지 않습니다.'}, 404)),
    );
    await expectLater(
      client.get<Map<String, dynamic>>('/api/v1/devices/x'),
      throwsA(
        isA<ApiException>()
            .having((e) => e.status, 'status', 404)
            .having((e) => e.message, 'message', '장치가 존재하지 않습니다.'),
      ),
    );
  });

  test('422 detail 목록은 첫 항목을 한국어 안내로 바꾼다', () async {
    final client = _client(
      _FakeAdapter(
        (_) => _json({
          'detail': [
            {
              'loc': ['body', 'number'],
              'msg': 'String should match pattern',
            },
          ],
        }, 422),
      ),
    );
    await expectLater(
      client.post<Map<String, dynamic>>('/api/v1/users/signup', body: {}),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          '학번은 숫자 4자리로 입력해 주세요.',
        ),
      ),
    );
  });

  test('연결 실패는 network 예외다', () async {
    final client = _client(
      _FakeAdapter(
        (options) => throw DioException.connectionError(
          requestOptions: options,
          reason: 'no route',
        ),
      ),
    );
    await expectLater(
      client.get<Map<String, dynamic>>('/health'),
      throwsA(
        isA<ApiException>()
            .having((e) => e.network, 'network', true)
            .having((e) => e.message, 'message', contains('인터넷')),
      ),
    );
  });

  test('본문은 JSON으로 보낸다', () async {
    final adapter = _FakeAdapter((_) => _json({'success': true}, 200));
    final client = _client(adapter);
    await client.post<Map<String, dynamic>>(
      '/api/v1/push-tokens',
      body: {'token': 't', 'platform': 'android'},
    );
    expect(adapter.requests.single.method, 'POST');
    expect(adapter.requests.single.data, {'token': 't', 'platform': 'android'});
  });

  group('방어', () {
    test('기대한 형식이 아닌 응답은 ApiException으로 바뀐다', () async {
      final api = _client(_FakeAdapter((_) => _json(['not', 'a', 'map'], 200)));
      expect(
        () => api.get<Map<String, dynamic>>('/api/v1/users/me'),
        throwsA(isA<ApiException>()),
      );
    });

    test('세션이 바뀐 뒤 늦게 온 401은 만료 이벤트를 내지 않는다', () async {
      final gate = Completer<void>();
      final api = _client(
        _FakeAdapter((_) async {
          await gate.future;
          return _json({'detail': '만료'}, 401);
        }),
      );
      var events = 0;
      api.unauthorizedEvents.stream.listen((_) => events++);
      final pending = api
          .get<Object?>('/api/v1/devices')
          .then<Object?>((value) => value, onError: (Object _) => null);
      api.sessionEpoch++; // 다른 사용자로 로그인한 상황
      gate.complete();
      await pending;
      await Future<void>.delayed(Duration.zero);
      expect(events, 0);
    });

    test('같은 세션의 401은 그대로 만료 이벤트를 낸다', () async {
      final api = _client(_FakeAdapter((_) => _json({'detail': '만료'}, 401)));
      var events = 0;
      api.unauthorizedEvents.stream.listen((_) => events++);
      await api.get<Object?>('/api/v1/devices').catchError((Object _) => null);
      await Future<void>.delayed(Duration.zero);
      expect(events, 1);
    });
  });

  group('오류 문구 한국어', () {
    Future<String> messageFor(Object body, int status) async {
      final api = _client(_FakeAdapter((_) => _json(body, status)));
      try {
        await api.post<Object?>('/api/v1/users/login', body: {});
      } on ApiException catch (e) {
        return e.message;
      }
      fail('ApiException이 나야 한다');
    }

    test('이메일 형식 검증 실패(422)는 한국어로 바뀐다', () async {
      final msg = await messageFor({
        'detail': [
          {
            'type': 'value_error',
            'loc': ['body', 'email'],
            'msg':
                'value is not a valid email address: The part after the @-sign is not valid. It should have a period.',
          },
        ],
      }, 422);
      expect(msg, '이메일 형식이 올바르지 않아요.');
    });

    test('학번 패턴 오류는 숫자 4자리 안내', () async {
      final msg = await messageFor({
        'detail': [
          {
            'type': 'string_pattern_mismatch',
            'loc': ['body', 'number'],
            'msg': "String should match pattern '^[0-9]{4}\$'",
          },
        ],
      }, 422);
      expect(msg, '학번은 숫자 4자리로 입력해 주세요.');
    });

    test('알 수 없는 영어 검증 오류는 일반 한국어 안내', () async {
      final msg = await messageFor({
        'detail': [
          {
            'type': 'x',
            'loc': ['body', 'foo'],
            'msg': 'Something odd',
          },
        ],
      }, 422);
      expect(msg, '입력한 내용을 다시 확인해 주세요.');
    });

    test('영어로만 된 서버 문구는 일반 한국어 안내로 바뀐다', () async {
      final msg = await messageFor({'detail': 'Internal error'}, 500);
      expect(msg, '요청을 처리하지 못했어요. (500)');
    });

    test('한국어 서버 문구는 그대로 보여 준다', () async {
      final msg = await messageFor({'detail': '이메일 또는 비밀번호가 올바르지 않습니다.'}, 401);
      expect(msg, '이메일 또는 비밀번호가 올바르지 않습니다.');
    });
  });
}
