import 'package:flutter/material.dart';

abstract final class JhyColors {
  static const background = Color(0xFF000000);
  static const surface = Color(0xFF171717);
  static const raised = Color(0xFF262626);
  static const border = Color(0xFF363636);
  static const text = Color(0xFFE5E5E5);
  static const muted = Color(0xFF8E8E93);
  static const purple = Color(0xFF9443F9);
  static const purpleDeep = Color(0xFF4B0D91);
  static const cyan = Color(0xFF00C0E8);
  static const green = Color(0xFF00C83F);
  static const red = Color(0xFFFF0000);
}

ThemeData buildJhyTheme() {
  const scheme = ColorScheme.dark(
    primary: JhyColors.purple,
    secondary: JhyColors.cyan,
    surface: JhyColors.surface,
    error: JhyColors.red,
    onPrimary: Colors.white,
    onSurface: JhyColors.text,
  );
  final base = ThemeData(
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: JhyColors.background,
    useMaterial3: true,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: JhyColors.text,
      displayColor: JhyColors.text,
      fontFamily: 'Pretendard',
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: JhyColors.background,
      foregroundColor: JhyColors.text,
      elevation: 0,
      centerTitle: true,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(
        color: JhyColors.text,
        fontSize: 16,
        fontWeight: FontWeight.w700,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: JhyColors.raised,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      hintStyle: const TextStyle(color: Color(0xFF737278), fontSize: 14),
      enabledBorder: OutlineInputBorder(
        borderSide: const BorderSide(color: JhyColors.border),
        borderRadius: BorderRadius.circular(8),
      ),
      focusedBorder: OutlineInputBorder(
        borderSide: const BorderSide(color: JhyColors.purple),
        borderRadius: BorderRadius.circular(8),
      ),
      errorBorder: OutlineInputBorder(
        borderSide: const BorderSide(color: JhyColors.red),
        borderRadius: BorderRadius.circular(8),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderSide: const BorderSide(color: JhyColors.red),
        borderRadius: BorderRadius.circular(8),
      ),
    ),
    dividerColor: const Color(0xFF252529),
  );
}
