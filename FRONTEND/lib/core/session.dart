import 'dart:async';

import 'package:flutter/foundation.dart';

import 'api_client.dart';
import 'auth_repository.dart';
import 'live_app_state.dart';
import 'models.dart';

/// 로그인 상태. 서버 쿠키 세션을 따라간다.
class Session extends ChangeNotifier {
  Session({required this.auth, required this.state});

  final AuthRepository auth;
  final LiveAppState state;

  UserProfile? user;

  /// 앱을 켠 직후 저장된 쿠키로 로그인 상태를 확인하는 중.
  bool restoring = true;
  bool _loggingOut = false;

  /// 로그인 직후(푸시 토큰 등록 등)와 로그아웃 직전(푸시 토큰 해제)에 부르는 훅.
  Future<void> Function()? afterLogin;
  Future<void> Function()? beforeLogout;
  VoidCallback? onExpired;

  bool get isAdmin => user?.isAdmin ?? false;
  bool get loggingOut => _loggingOut;

  Future<void> restore() async {
    try {
      await _loadProfile(restored: true);
    } on ApiException catch (error) {
      if (error.unauthorized) {
        expire();
      } else {
        user = null;
      }
    } finally {
      restoring = false;
      notifyListeners();
    }
  }

  /// 성공하면 null, 실패하면 화면에 보여 줄 메시지.
  Future<String?> login(String email, String password) async {
    try {
      await auth.login(email.trim().toLowerCase(), password);
      await _loadProfile();
    } on ApiException catch (error) {
      user = null;
      return error.message;
    }
    restoring = false;
    notifyListeners();
    return null;
  }

  Future<void> _loadProfile({bool restored = false}) async {
    final profile = await auth.me();
    user = profile;
    state.bindUser(profile, restored: restored);
    if (!profile.isAdmin) await state.loadAccount();
    if (!identical(user, profile)) return;
    final hook = afterLogin;
    if (hook != null) {
      unawaited(
        Future<void>.sync(hook).catchError((Object error) {
          debugPrint('로그인 후 푸시 등록 실패: $error');
        }),
      );
    }
  }

  Future<void> logout() async {
    if (_loggingOut) return;
    _loggingOut = true;
    try {
      final hook = beforeLogout;
      if (hook != null) {
        try {
          await hook();
        } on Object {
          // 토큰 해제 실패가 로그아웃을 막으면 안 된다.
        }
      }
      try {
        await auth.logout();
      } on ApiException {
        // 서버에 닿지 않아도 기기에서는 로그아웃한다.
      }
    } finally {
      _loggingOut = false;
      expire();
    }
  }

  /// 세션이 끝났다(401 또는 로그아웃). 개인 데이터를 지운다.
  void expire() {
    user = null;
    onExpired?.call();
    state.clearUserData();
    notifyListeners();
  }

  Future<String?> updateProfile({String? name, String? number}) async {
    final previousUser = user;
    try {
      final profile = await auth.updateProfile(name: name, number: number);
      if (_loggingOut || !identical(user, previousUser)) return null;
      user = profile;
      state.setProfile(name: profile.name, email: profile.email);
      notifyListeners();
    } on ApiException catch (error) {
      return error.message;
    }
    return null;
  }
}
