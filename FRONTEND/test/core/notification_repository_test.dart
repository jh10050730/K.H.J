import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/core/api_client.dart';
import 'package:jhy_flutter_app/core/repository.dart';

import '../support/fake_auth.dart';

void main() {
  test('읽음 API는 개별 ID를 보내고 전체 읽음은 본문을 생략한다', () async {
    final adapter = FakeAdapter(
      (_) => jsonBody({'success': true, 'updated': 1}),
    );
    final repo = ApiRepository(
      ApiClient(dio: Dio()..httpClientAdapter = adapter),
    );

    await repo.markNotificationsRead(ids: ['n1']);
    await repo.markNotificationsRead();

    expect(adapter.requests.map((r) => r.method), ['POST', 'POST']);
    expect(adapter.requests.map((r) => r.path), [
      '/api/v1/notifications/read',
      '/api/v1/notifications/read',
    ]);
    expect(adapter.requests.first.data, {
      'ids': ['n1'],
    });
    expect(adapter.requests.last.data, isNull);
  });

  test('읽음 API에 요청당 최대 100개의 ID를 보낸다', () async {
    final adapter = FakeAdapter(
      (_) => jsonBody({'success': true, 'updated': 1}),
    );
    final repo = ApiRepository(
      ApiClient(dio: Dio()..httpClientAdapter = adapter),
    );
    final ids = List.generate(101, (index) => 'n$index');

    await repo.markNotificationsRead(ids: ids);

    expect(adapter.requests.map((r) => r.data), [
      {'ids': ids.take(100).toList()},
      {
        'ids': ['n100'],
      },
    ]);
  });

  test('읽음 API의 success가 false면 실패로 처리한다', () async {
    final adapter = FakeAdapter(
      (_) => jsonBody({'success': false, 'updated': 0}),
    );
    final repo = ApiRepository(
      ApiClient(dio: Dio()..httpClientAdapter = adapter),
    );

    await expectLater(
      repo.markNotificationsRead(),
      throwsA(isA<ApiException>()),
    );
  });
}
