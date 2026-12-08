import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhy_flutter_app/core/app_update.dart';
import 'package:package_info_plus/package_info_plus.dart';

Map<String, dynamic> release(
  String tag, {
  String apk = 'K.H.J.apk',
  bool draft = false,
  String body = '',
}) => {
  'tag_name': tag,
  'draft': draft,
  'prerelease': false,
  'body': body,
  'assets': [
    {
      'name': apk,
      'browser_download_url':
          'https://github.com/jh10050730/K.H.J/releases/download/$tag/$apk',
    },
  ],
};

/// GitHub 대신 정해 둔 릴리스 목록을 돌려주는 Dio.
Dio fakeGitHub(List<Map<String, dynamic>> releases, {bool fail = false}) {
  final dio = Dio();
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) => fail
          ? handler.reject(
              DioException(requestOptions: options, message: 'offline'),
            )
          : handler.resolve(
              Response(
                requestOptions: options,
                data: releases,
                statusCode: 200,
              ),
            ),
    ),
  );
  return dio;
}

void main() {
  test('설정의 버전 정보는 설치된 앱 버전을 그대로 쓴다', () async {
    PackageInfo.setMockInitialValues(
      appName: 'K.H.J',
      packageName: 'com.teamjhy.jhy_flutter_app',
      version: '1.0.1',
      buildNumber: '2',
      buildSignature: '',
    );
    expect(await installedAppVersion(), '1.0.1');
  });

  test('버전은 숫자 단위로 비교한다(1.0.10이 1.0.9보다 새 버전)', () {
    expect(compareVersions('1.0.10', '1.0.9'), greaterThan(0));
    expect(compareVersions('1.0.1', '1.0.1+2'), 0);
    expect(compareVersions('1.1', '1.0.9'), greaterThan(0));
    expect(compareVersions('1.0.0', '1.0'), 0);
    expect(compareVersions('0.9.9', '1.0.0'), lessThan(0));
    expect(parseVersion('v2.3.4'), [2, 3, 4]);
    expect(parseVersion('beta'), isNull);
  });

  test('설치된 것보다 새 앱 릴리스가 있으면 가장 새 버전을 알려 준다', () async {
    final updater = AppUpdater(
      dio: fakeGitHub([
        release('app-v1.0.2', body: '토글 수정'),
        release('app-v1.0.10', body: '최신'),
        release('server-v9.9.9'),
        release('app-v2.0.0', draft: true),
        release('app-v3.0.0', apk: 'notes.txt'),
      ]),
      currentVersion: () async => '1.0.1',
    );
    final found = await updater.check();
    expect(found?.version, '1.0.10');
    expect(found?.notes, '최신');
    expect(found?.downloadUrl.toString(), endsWith('/app-v1.0.10/K.H.J.apk'));
  });

  test('최신 버전이거나 확인에 실패하면 아무것도 알리지 않는다', () async {
    expect(
      await AppUpdater(
        dio: fakeGitHub([release('app-v1.0.1')]),
        currentVersion: () async => '1.0.1',
      ).check(),
      isNull,
    );
    expect(
      await AppUpdater(
        dio: fakeGitHub([release('app-v1.0.0')]),
        currentVersion: () async => '1.0.1',
      ).check(),
      isNull,
    );
    expect(
      await AppUpdater(
        dio: fakeGitHub([], fail: true),
        currentVersion: () async => '1.0.1',
      ).check(),
      isNull,
    );
  });

  testWidgets('새 버전 안내 창은 버전과 바뀐 점을 보여 주고 나중에로 닫힌다', (tester) async {
    final release = AppRelease(
      version: '1.0.2',
      downloadUrl: Uri.parse('https://example.com/K.H.J.apk'),
      notes: '설정 토글이 부드럽게 움직여요.',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => UpdateDialog(release: release),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('새 버전(1.0.2)이 있어요'), findsOneWidget);
    expect(find.byKey(const Key('updateNow')), findsOneWidget);
    await tester.tap(find.byKey(const Key('updateLater')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('updateDialog')), findsNothing);
  });
}
