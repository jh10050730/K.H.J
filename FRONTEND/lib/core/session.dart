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

  /// 복원 중 서버에 닿지 못했을 때의 안내 문구. 쿠키가 유효할 수 있으므로
  /// 로그인 화면 대신 로딩 화면에서 '다시 시도'를 보여 준다.
  String? restoreError;
  bool _loggingOut = false;

  /// 로그인 직후(푸시 토큰 등록 등)와 로그아웃 직전(푸시 토큰 해제)에 부르는 훅.
  Future<void> Function()? afterLogin;
  Future<void> Function()? beforeLogout;
  VoidCallback? onExpired;

  bool get isAdmin => user?.isAdmin ?? false;
  bool get loggingOut => _loggingOut;

  Future<void> restore() async {
    restoreError = null;
    // 자동 로그인을 끈 채 로그인했으면 앱을 다시 켤 때 로그인 화면부터 보여 준다.
    // (아직 고른 적이 없으면 예전처럼 저장된 로그인을 이어 쓴다.)
    if (state.autoLogin == false) {
      try {
        await auth.forgetLocalSession();
      } on Object catch (error) {
        debugPrint('로그인 쿠키 정리 실패: $error');
      }
      user = null;
      restoring = false;
      notifyListeners();
      return;
    }
    try {
      await _loadProfile(restored: true);
    } on ApiException catch (error) {
      if (error.unauthorized) {
        expire();
      } else {
        user = null;
        if (error.network || (error.status ?? 0) >= 500) {
          restoreError = error.message;
        }
      }
    } finally {
      restoring = false;
      notifyListeners();
    }
  }

  /// 성공하면 null, 실패하면 화면에 보여 줄 메시지.
  /// 관리자 로그인 2단계를 기다리는 계정 이메일. 없으면 null.
  String? pendingCodeEmail;

  /// 인증번호를 받을 수 있는 이메일(일부 가림). 하나를 골라 [requestLoginCode]로 보낸다.
  List<String> pendingCodeOptions = const [];

  /// 성공하면 null, 실패하면 화면에 보여 줄 메시지. 관리자는 null을 돌려주고
  /// [pendingCodeEmail]을 채운다. 그 뒤 [verifyLoginCode]로 마무리한다.
  /// 자동 로그인 체크 상태(관리자 2단계 동안 기억한다).
  bool _remember = false;

  Future<String?> login(
    String email,
    String password, {
    bool remember = false,
  }) async {
    final normalized = email.trim().toLowerCase();
    pendingCodeEmail = null;
    pendingCodeOptions = const [];
    _remember = remember;
    state.autoLogin = remember;
    try {
      final start = await auth.login(normalized, password, remember: remember);
      if (start.codeRequired) {
        pendingCodeEmail = normalized;
        pendingCodeOptions = start.codeEmails;
        notifyListeners();
        return null;
      }
      await _loadProfile();
    } on ApiException catch (error) {
      user = null;
      return error.message;
    }
    restoring = false;
    notifyListeners();
    return null;
  }

  /// 관리자 로그인 2단계: 고른 이메일([index])로 인증번호를 보낸다. 성공하면 null.
  Future<String?> requestLoginCode(String password, int index) async {
    final email = pendingCodeEmail;
    if (email == null) return '처음부터 다시 로그인해 주세요.';
    try {
      final start = await auth.login(email, password, codeEmailIndex: index);
      if (!start.codeSent) return '인증번호를 보내지 못했어요. 다시 시도해 주세요.';
    } on ApiException catch (error) {
      return error.message;
    }
    return null;
  }

  /// 관리자 로그인 2단계. 성공하면 null, 실패하면 메시지.
  Future<String?> verifyLoginCode(String code) async {
    final email = pendingCodeEmail;
    if (email == null) return '처음부터 다시 로그인해 주세요.';
    try {
      await auth.verifyLoginCode(email, code.trim(), remember: _remember);
      await _loadProfile();
    } on ApiException catch (error) {
      user = null;
      return error.message;
    }
    pendingCodeEmail = null;
    pendingCodeOptions = const [];
    restoring = false;
    notifyListeners();
    return null;
  }

  void cancelLoginCode() {
    pendingCodeEmail = null;
    pendingCodeOptions = const [];
    notifyListeners();
  }

  /// 복원에 실패한 뒤 로딩 화면의 '다시 시도'.
  Future<void> retryRestore() async {
    restoring = true;
    restoreError = null;
    notifyListeners();
    await restore();
  }

  /// 로딩 화면 대신 로그인 화면으로 간다(복원 실패 후 사용자가 고를 때).
  void skipRestore() {
    restoreError = null;
    notifyListeners();
  }

  Future<void> _loadProfile({bool restored = false}) async {
    final profile = await auth.me();
    user = profile;
    state.bindUser(profile, restored: restored);
    if (!profile.isAdmin) {
      // 앱을 다시 켤 때는 계정 확인만 끝나면 바로 화면을 연다. 즐겨찾기·구독·
      // 알림 이력은 화면이 뜬 뒤 채운다(잠든 서버에서 시작 대기를 줄인다).
      final account = state.loadAccount();
      if (restored) {
        unawaited(account);
      } else {
        await account;
      }
    }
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

  Future<String?> updateProfile({
    String? name,
    String? number,
    Gender? gender,
  }) async {
    final previousUser = user;
    try {
      final profile = await auth.updateProfile(
        name: name,
        number: number,
        gender: gender,
      );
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
