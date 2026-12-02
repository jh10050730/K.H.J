import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_theme.dart';
import 'screens/admin_screens.dart';
import 'screens/auth_screens.dart';
import 'screens/main_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.black,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Colors.black,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const JhyApp());
}

class JhyApp extends StatelessWidget {
  const JhyApp({super.key, this.mockRoleOverride});

  static const _mockRole = String.fromEnvironment('JHY_MOCK_ROLE');
  final String? mockRoleOverride;

  @override
  Widget build(BuildContext context) {
    final mockRole = mockRoleOverride ?? _mockRole;
    final preview = Uri.base.queryParameters['preview'];
    final previewIndex = switch (preview) {
      'notice' => 0,
      'home' => 1,
      'my' => 2,
      'settings' => 3,
      _ => null,
    };
    final adminPreviewIndex = switch (preview) {
      'admin-notice' => 0,
      'admin' || 'admin-home' || 'admin-error' => 1,
      'admin-my' => 2,
      _ => null,
    };
    return MaterialApp(
      title: 'J.H.Y 건조기 알림',
      debugShowCheckedModeBanner: false,
      theme: buildJhyTheme(),
      home: adminPreviewIndex != null
          ? AdminShell(
              initialIndex: adminPreviewIndex,
              showErrorOnStart: preview == 'admin-error',
            )
          : previewIndex != null
          ? MainShell(initialIndex: previewIndex)
          : mockRole == 'admin'
          ? const AdminShell()
          : mockRole == 'user'
          ? const MainShell()
          : const LoginScreen(),
    );
  }
}
