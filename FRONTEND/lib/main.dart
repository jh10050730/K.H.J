import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_theme.dart';
import 'core/app_services.dart';
import 'core/app_update.dart';
import 'screens/admin_screens.dart';
import 'screens/auth_screens.dart';
import 'screens/main_shell.dart';
import 'screens/splash_screen.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final services = await AppServices.create();
  unawaited(services.session.restore());
  runApp(JhyApp(services: services));
  // 시작 화면이 지나간 뒤 새 버전이 있는지 한 번 확인한다(없거나 실패하면 아무것도 띄우지 않는다).
  unawaited(
    Future<void>.delayed(
      const Duration(seconds: 3),
      () => AppUpdater().checkAndPrompt(services.navigatorKey),
    ),
  );
}

class JhyApp extends StatelessWidget {
  const JhyApp({required this.services, super.key});

  final AppServices services;
  static final _lightTheme = buildJhyTheme(Brightness.light);
  static final _darkTheme = buildJhyTheme(Brightness.dark);

  @override
  Widget build(BuildContext context) {
    return AppScope(
      services: services,
      child: ListenableBuilder(
        listenable: services.state,
        child: const _Root(),
        builder: (context, home) => MaterialApp(
          title: 'K.H.J 건조기 알림',
          debugShowCheckedModeBanner: false,
          theme: _lightTheme,
          darkTheme: _darkTheme,
          themeMode: services.state.themeMode,
          themeAnimationDuration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 200),
          navigatorKey: services.navigatorKey,
          builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
            value: jhySystemUiOverlayStyle(
              Theme.of(context).brightness,
              context.jhy.background,
            ),
            child: child!,
          ),
          home: home,
        ),
      ),
    );
  }
}

/// 로그인 상태에 따라 첫 화면을 고른다. 세션이 끝나면 저절로 로그인 화면으로 돌아간다.
class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final session = AppScope.of(context).session;
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final Widget page;
        if (session.restoring) {
          page = const LoadingSplash(key: ValueKey('splash'));
        } else if (session.restoreError != null) {
          page = LoadingSplash(
            key: const ValueKey('splash'),
            error: session.restoreError,
            onRetry: session.retryRestore,
            onSkip: session.skipRestore,
          );
        } else if (session.user == null) {
          page = const LoginScreen();
        } else {
          page = session.isAdmin ? const AdminShell() : const MainShell();
        }
        final duration = jhyMotion(context, 240);
        return AnimatedSwitcher(
          duration: duration,
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) => Builder(
            builder: (context) => MediaQuery.disableAnimationsOf(context)
                ? child
                : jhyFadeScale(child, animation, start: .98),
          ),
          layoutBuilder: (current, previous) => Stack(
            fit: StackFit.expand,
            children: [
              if (duration != Duration.zero)
                for (final child in previous)
                  ExcludeFocus(
                    child: ExcludeSemantics(child: IgnorePointer(child: child)),
                  ),
              ?current,
            ],
          ),
          child: page,
        );
      },
    );
  }
}
