import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets.dart';

/// 설치된 앱 버전(예: 1.0.1). 알 수 없으면 빈 문자열.
Future<String> installedAppVersion() async {
  try {
    return (await PackageInfo.fromPlatform()).version;
  } catch (_) {
    return '';
  }
}

/// 새 버전 안내: 앱을 켜면 GitHub 릴리스에서 최신 앱 버전을 확인하고, 더 새 버전이 있으면 내려받기를 권한다.
///
/// 릴리스 규칙: 태그는 `app-v<버전>`(예: app-v1.0.2), 첨부 파일은 `.apk` 하나, 본문은 바뀐 점(앱에 그대로 보여 준다).
/// 플레이 스토어로 배포하는 빌드는 `--dart-define=STORE_BUILD=true`로 만들어 이 확인을 끈다
/// (스토어 앱은 스토어가 업데이트하고, 스토어 밖 설치 파일을 권하면 정책 위반이다).
class AppUpdater {
  AppUpdater({Dio? dio, Future<String> Function()? currentVersion})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 8),
            ),
          ),
      _currentVersion = currentVersion ?? _installedVersion;

  static const repo = 'jh10050730/K.H.J';
  static const tagPrefix = 'app-v';
  static const enabled = !bool.fromEnvironment('STORE_BUILD');

  final Dio _dio;
  final Future<String> Function() _currentVersion;

  static Future<String> _installedVersion() async =>
      (await PackageInfo.fromPlatform()).version;

  /// 설치된 것보다 새 버전이 있으면 그 정보를, 없거나 확인할 수 없으면 null을 준다(오류는 조용히 넘긴다).
  Future<AppRelease?> check() async {
    if (!enabled) return null;
    try {
      final response = await _dio.get<List<dynamic>>(
        'https://api.github.com/repos/$repo/releases',
        queryParameters: {'per_page': 20},
        options: Options(headers: {'Accept': 'application/vnd.github+json'}),
      );
      final current = await _currentVersion();
      AppRelease? best;
      for (final item in response.data ?? const []) {
        final release = AppRelease.fromJson(item as Map<String, dynamic>);
        if (release == null) continue;
        if (best == null ||
            compareVersions(release.version, best.version) > 0) {
          best = release;
        }
      }
      if (best == null || compareVersions(best.version, current) <= 0) {
        return null;
      }
      return best;
    } catch (_) {
      return null;
    }
  }

  /// 앱을 켠 뒤 한 번 확인하고, 새 버전이 있으면 안내 창을 띄운다.
  Future<void> checkAndPrompt(GlobalKey<NavigatorState> navigatorKey) async {
    final release = await check();
    final context = navigatorKey.currentContext;
    if (release == null || context == null || !context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => UpdateDialog(release: release),
    );
  }
}

class AppRelease {
  const AppRelease({
    required this.version,
    required this.downloadUrl,
    required this.notes,
  });

  final String version;
  final Uri downloadUrl;
  final String notes;

  /// 앱 릴리스(태그 app-v…, .apk 첨부, 초안·사전 공개 아님)만 받는다.
  static AppRelease? fromJson(Map<String, dynamic> json) {
    final tag = json['tag_name'];
    if (tag is! String || !tag.startsWith(AppUpdater.tagPrefix)) return null;
    if (json['draft'] == true || json['prerelease'] == true) return null;
    final version = tag.substring(AppUpdater.tagPrefix.length);
    if (parseVersion(version) == null) return null;
    final assets = (json['assets'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    final apk = assets
        .where(
          (a) => (a['name'] as String? ?? '').toLowerCase().endsWith('.apk'),
        )
        .firstOrNull;
    final url = Uri.tryParse(apk?['browser_download_url'] as String? ?? '');
    if (url == null || !url.isScheme('https')) return null;
    return AppRelease(
      version: version,
      downloadUrl: url,
      notes: (json['body'] as String? ?? '').trim(),
    );
  }
}

/// "1.2.3"(앞의 v·뒤의 +빌드번호는 무시)을 [1, 2, 3]으로. 숫자가 아니면 null.
List<int>? parseVersion(String text) {
  final core = text.trim().replaceFirst(RegExp('^v'), '').split('+').first;
  final parts = core.split('.');
  final numbers = parts.map(int.tryParse).toList();
  if (parts.isEmpty || numbers.contains(null)) return null;
  return numbers.cast<int>();
}

/// a가 b보다 새 버전이면 양수, 같으면 0, 옛 버전이면 음수.
int compareVersions(String a, String b) {
  final x = parseVersion(a) ?? const [0];
  final y = parseVersion(b) ?? const [0];
  for (var i = 0; i < x.length || i < y.length; i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d;
  }
  return 0;
}

class UpdateDialog extends StatelessWidget {
  const UpdateDialog({required this.release, super.key});

  final AppRelease release;

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const Key('updateDialog'),
    title: Text('새 버전(${release.version})이 있어요'),
    content: SingleChildScrollView(
      child: Text(
        keepWords(
          release.notes.isEmpty ? '업데이트하면 더 안정적으로 쓸 수 있어요.' : release.notes,
        ),
      ),
    ),
    actions: [
      TextButton(
        key: const Key('updateLater'),
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('나중에'),
      ),
      FilledButton(
        key: const Key('updateNow'),
        onPressed: () async {
          final opened = await launchUrl(
            release.downloadUrl,
            mode: LaunchMode.externalApplication,
          );
          if (!context.mounted) return;
          if (!opened) {
            showJhySnackBar(
              context,
              const SnackBar(content: Text('내려받기 화면을 열지 못했어요.')),
            );
          }
          Navigator.of(context).pop();
        },
        child: const Text('업데이트'),
      ),
    ],
  );
}
