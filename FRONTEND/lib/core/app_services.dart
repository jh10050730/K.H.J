import 'dart:async';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'admin_repository.dart';
import 'api_client.dart';
import 'auth_repository.dart';
import 'live_app_state.dart';
import 'push_service.dart';
import 'repository.dart';
import 'session.dart';

/// 앱 전체가 함께 쓰는 서버 연결·상태 묶음. 화면은 [AppScope.of]로 꺼내 쓴다.
class AppServices {
  AppServices({
    required this.repo,
    required this.auth,
    required this.admin,
    required this.state,
    required this.session,
    this.api,
    this.push,
  }) {
    final push = this.push;
    if (push != null) {
      session
        ..afterLogin = push.register
        ..beforeLogout = push.unregister
        ..onExpired = () => unawaited(push.unregister(notifyServer: false));
    }
    // 사용자가 바뀌면 이전 요청의 늦은 401을 무시하도록 세대를 올린다.
    String? lastUserId = session.user?.userId;
    session.addListener(() {
      final id = session.user?.userId;
      if (id != lastUserId) {
        lastUserId = id;
        api?.sessionEpoch++;
      }
    });
    _unauthorized = api?.unauthorizedEvents.stream.listen((_) {
      if (session.user == null || session.loggingOut) return;
      session.expire();
      navigatorKey.currentState?.popUntil((route) => route.isFirst);
    });
  }

  /// 저장된 쿠키·설정으로 실제 서버에 연결한 묶음.
  static Future<AppServices> create() async {
    final dir = await getApplicationDocumentsDirectory();
    final jar = PersistCookieJar(storage: FileStorage('${dir.path}/.cookies/'));
    final api = ApiClient(jar: jar);
    final prefs = await SharedPreferences.getInstance();
    final repo = ApiRepository(api);
    final auth = ApiAuthRepository(api);
    final admin = ApiAdminRepository(api);
    final state = LiveAppState(repo: repo, prefs: prefs);
    final push = PushService(repo: repo, state: state);
    await push.init();
    return AppServices(
      api: api,
      push: push,
      repo: repo,
      auth: auth,
      admin: admin,
      state: state,
      session: Session(auth: auth, state: state),
    );
  }

  final ApiClient? api;
  final PushService? push;
  final Repository repo;
  final AuthRepository auth;
  final AdminRepository admin;
  final LiveAppState state;
  final Session session;
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  StreamSubscription<void>? _unauthorized;

  void dispose() {
    _unauthorized?.cancel();
    push?.dispose();
    state.dispose();
    session.dispose();
  }
}

class AppScope extends InheritedWidget {
  const AppScope({required this.services, required super.child, super.key});

  final AppServices services;

  static AppServices of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope가 위젯 트리 위에 없습니다.');
    return scope!.services;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      services != oldWidget.services;
}
