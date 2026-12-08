import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

abstract final class JhyColors {
  static const purple = Color(0xFF9443F9);
  static const cyan = Color(0xFF00C0E8);
  static const green = Color(0xFF00C83F);
  static const red = Color(0xFFFF0000);
}

@immutable
class JhyPalette extends ThemeExtension<JhyPalette> {
  const JhyPalette({
    required this.background,
    required this.surface,
    required this.raised,
    required this.border,
    required this.text,
    required this.emphasis,
    required this.muted,
    required this.subtle,
    required this.secondaryText,
    required this.divider,
    required this.inputFill,
    required this.inputHint,
    required this.authBackground,
    required this.authLabel,
    required this.authHint,
    required this.authBorder,
    required this.accountDivider,
    required this.overlayBorder,
    required this.navSurface,
    required this.navIcon,
    required this.bannerSurface,
    required this.bannerBorder,
    required this.bannerShadow,
    required this.tabMuted,
    required this.adminTabMuted,
    required this.adminBorder,
    required this.avatarSurface,
    required this.floorSurface,
    required this.floorLabel,
    required this.mapEmpty,
    required this.mapUnlinked,
    required this.mapOnStatus,
    required this.sheetBorder,
    required this.adminSheetBorder,
    required this.sheetClose,
    required this.reportDisabledFill,
    required this.errorSoft,
    required this.disabledFill,
    required this.disabledText,
    required this.alertDisabledFill,
    required this.alertDisabledText,
    required this.alertEnabledFill,
    required this.alertEnabledText,
    required this.brandText,
    required this.chipTintText,
    required this.greenText,
    required this.cyanText,
    required this.redText,
    required this.badgeBorder,
    required this.noticeDivider,
    required this.authIcon,
    required this.authSheetBorder,
    required this.alertEnabledBorder,
    required this.switchOn,
    required this.switchOff,
    required this.favorite,
    required this.sheetGradient,
    required this.adminSheetGradient,
  });

  final Color background;
  final Color surface;
  final Color raised;
  final Color border;
  final Color text;
  final Color emphasis;
  final Color muted;
  final Color subtle;
  final Color secondaryText;
  final Color divider;
  final Color inputFill;
  final Color inputHint;
  final Color authBackground;
  final Color authLabel;
  final Color authHint;
  final Color authBorder;
  final Color accountDivider;
  final Color overlayBorder;
  final Color navSurface;
  final Color navIcon;
  final Color bannerSurface;
  final Color bannerBorder;
  final Color bannerShadow;
  final Color tabMuted;
  final Color adminTabMuted;
  final Color adminBorder;
  final Color avatarSurface;
  final Color floorSurface;
  final Color floorLabel;
  final Color mapEmpty;
  final Color mapUnlinked;
  final Color mapOnStatus;
  final Color sheetBorder;
  final Color adminSheetBorder;
  final Color sheetClose;
  final Color reportDisabledFill;
  final Color errorSoft;
  final Color disabledFill;
  final Color disabledText;
  final Color alertDisabledFill;
  final Color alertDisabledText;
  final Color alertEnabledFill;
  final Color alertEnabledText;
  final Color brandText;
  final Color chipTintText;
  final Color greenText;
  final Color cyanText;
  final Color redText;
  final Color badgeBorder;
  final Color noticeDivider;
  final Color authIcon;
  final Color authSheetBorder;
  final Color alertEnabledBorder;
  final Color switchOn;
  final Color switchOff;
  final Color favorite;
  final LinearGradient sheetGradient;
  final LinearGradient adminSheetGradient;

  static const dark = JhyPalette(
    background: Color(0xFF000000),
    surface: Color(0xFF171717),
    raised: Color(0xFF262626),
    border: Color(0xFF363636),
    text: Color(0xFFE5E5E5),
    emphasis: Color(0xFFFFFFFF),
    muted: Color(0xFF8E8E93),
    subtle: Color(0xFF808080),
    secondaryText: Color(0xFFB2B2B2),
    divider: Color(0xFF252529),
    inputFill: Color(0xFF262626),
    inputHint: Color(0xFF737278),
    authBackground: Color(0xFF191919),
    authLabel: Color(0xFFB1B1B1),
    authHint: Color(0xFF999999),
    authBorder: Color(0xFF4C4C4C),
    accountDivider: Color(0xFF3A3A3C),
    overlayBorder: Color(0xFF666666),
    navSurface: Color(0xFF1B1B1B),
    navIcon: Color(0xFFE3E3E3),
    bannerSurface: Color(0xFF2F2F33),
    bannerBorder: Color.from(alpha: .1, red: 1, green: 1, blue: 1),
    bannerShadow: Color(0x8C000000),
    tabMuted: Color(0xFF4C4C4C),
    adminTabMuted: Color(0xFF3B3B3B),
    adminBorder: Color(0xFF9A9A9A),
    avatarSurface: Color(0xFF2B3038),
    floorSurface: Color(0xFF3A3A3A),
    floorLabel: Color(0xFF9A9A9A),
    mapEmpty: Color(0xFF414141),
    mapUnlinked: Color(0xFF5A5A5A),
    mapOnStatus: Colors.white,
    sheetBorder: Color(0xFF5C5C5C),
    adminSheetBorder: Color(0xFF67606E),
    sheetClose: Color(0xFFC8C8C8),
    reportDisabledFill: Color(0x33808080),
    errorSoft: Color(0xFFFF7A72),
    disabledFill: Color(0xFF2C2B30),
    disabledText: Color(0xFF6F6E76),
    alertDisabledFill: Color(0xFF808080),
    alertDisabledText: Color(0xFFFFFFFF),
    alertEnabledFill: Color(0xFFB2B2B2),
    alertEnabledText: Color(0xFF4C4C4C),
    brandText: Color(0xFF9443F9),
    chipTintText: Color(0xFFD6BBFF),
    greenText: Color(0xFF00C83F),
    cyanText: Color(0xFF00C0E8),
    redText: Color(0xFFFF0000),
    badgeBorder: Color(0xFF333333),
    noticeDivider: Color(0xFF808080),
    authIcon: Color(0xFF4C4C4C),
    authSheetBorder: Color(0xFF444444),
    alertEnabledBorder: Color(0xFFFFFFFF),
    switchOn: Color(0xFF9E54F9),
    switchOff: Color(0xFF999999),
    favorite: Color(0xFFFFD60A),
    sheetGradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      // Figma 상세 시트(회색 유리)에 맞춰 검정 대신 밝은 회색 톤으로 둔다.
      colors: [
        Color(0x993A3A42),
        Color(0xCC2E2E35),
        Color(0xF2242429),
        Color(0xFF202024),
      ],
      stops: [0, .45, .68, 1],
    ),
    adminSheetGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xD926183A), Color(0xD016282B), Color(0xEB000000)],
      stops: [0, .38, 1],
    ),
  );

  static const light = JhyPalette(
    background: Color(0xFFF5F5F7),
    surface: Color(0xFFFFFFFF),
    raised: Color(0xFFFFFFFF),
    border: Color(0xFFD6D6DD),
    text: Color(0xFF111111),
    emphasis: Color(0xFF111111),
    muted: Color(0xFF6E6E73),
    subtle: Color(0xFF6E6E73),
    secondaryText: Color(0xFF6E6E73),
    divider: Color(0xFFE5E5EA),
    inputFill: Color(0xFFEFEFF3),
    inputHint: Color(0xFF6E6E73),
    authBackground: Color(0xFFF5F5F7),
    authLabel: Color(0xFF6E6E73),
    authHint: Color(0xFF6E6E73),
    authBorder: Color(0xFFD6D6DD),
    accountDivider: Color(0xFFE5E5EA),
    overlayBorder: Color(0xFFD6D6DD),
    navSurface: Color(0xFFFFFFFF),
    navIcon: Color(0xFF585860),
    bannerSurface: Color(0xFFFFFFFF),
    bannerBorder: Color(0xFFE5E5EA),
    bannerShadow: Color(0x26000000),
    tabMuted: Color(0xFF6E6E73),
    adminTabMuted: Color(0xFF6E6E73),
    adminBorder: Color(0xFFCACAD2),
    avatarSurface: Color(0xFFE8EAF2),
    floorSurface: Color(0xFFE5E5EA),
    floorLabel: Color(0xFF5E5E65),
    mapEmpty: Color(0xFFD8D8DF),
    mapUnlinked: Color(0xFF6E6E73),
    mapOnStatus: Color(0xFF111111),
    // 유리 가장자리의 밝은 테두리
    sheetBorder: Color(0xE6FFFFFF),
    adminSheetBorder: Color(0xE6FFFFFF),
    sheetClose: Color(0xFF6E6E73),
    reportDisabledFill: Color(0xFFE5E5EA),
    errorSoft: Color(0xFFAF2020),
    disabledFill: Color(0xFFE5E5EA),
    disabledText: Color(0xFF6E6E73),
    alertDisabledFill: Color(0xFFE5E5EA),
    alertDisabledText: Color(0xFF6E6E73),
    alertEnabledFill: Color(0xFFEDE3FD),
    alertEnabledText: Color(0xFF522099),
    brandText: Color(0xFF762ACE),
    chipTintText: Color(0xFF5924A1),
    greenText: Color(0xFF00772A),
    cyanText: Color(0xFF006C83),
    redText: Color(0xFFBD1515),
    badgeBorder: Color(0xFFE5E5EA),
    noticeDivider: Color(0xFFE5E5EA),
    authIcon: Color(0xFF6E6E73),
    authSheetBorder: Color(0xFFE5E5EA),
    alertEnabledBorder: Color(0xFFD2B9F5),
    switchOn: Color(0xFF9443F9),
    switchOff: Color(0xFF6E6E73),
    // 흰 배경에서도 노랗게 보이는 별색(테두리는 화면에서 진하게 덧그린다).
    favorite: Color(0xFFFFB800),
    sheetGradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      // 다크 모드와 같은 유리 느낌: 위쪽은 흐린 배경이 비치고 아래로 갈수록 불투명해진다.
      colors: [
        Color(0x8CFFFFFF),
        Color(0xB8FCFCFE),
        Color(0xEBF7F7FA),
        Color(0xFFF5F5F7),
      ],
      stops: [0, .45, .68, 1],
    ),
    adminSheetGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xB3F2E9FF), Color(0xB8E7F8FA), Color(0xEBF5F5F7)],
      stops: [0, .38, 1],
    ),
  );

  @override
  JhyPalette copyWith({
    Color? background,
    Color? surface,
    Color? raised,
    Color? border,
    Color? text,
    Color? emphasis,
    Color? muted,
    Color? subtle,
    Color? secondaryText,
    Color? divider,
    Color? inputFill,
    Color? inputHint,
    Color? authBackground,
    Color? authLabel,
    Color? authHint,
    Color? authBorder,
    Color? accountDivider,
    Color? overlayBorder,
    Color? navSurface,
    Color? navIcon,
    Color? bannerSurface,
    Color? bannerBorder,
    Color? bannerShadow,
    Color? tabMuted,
    Color? adminTabMuted,
    Color? adminBorder,
    Color? avatarSurface,
    Color? floorSurface,
    Color? floorLabel,
    Color? mapEmpty,
    Color? mapUnlinked,
    Color? mapOnStatus,
    Color? sheetBorder,
    Color? adminSheetBorder,
    Color? sheetClose,
    Color? reportDisabledFill,
    Color? errorSoft,
    Color? disabledFill,
    Color? disabledText,
    Color? alertDisabledFill,
    Color? alertDisabledText,
    Color? alertEnabledFill,
    Color? alertEnabledText,
    Color? brandText,
    Color? chipTintText,
    Color? greenText,
    Color? cyanText,
    Color? redText,
    Color? badgeBorder,
    Color? noticeDivider,
    Color? authIcon,
    Color? authSheetBorder,
    Color? alertEnabledBorder,
    Color? switchOn,
    Color? switchOff,
    Color? favorite,
    LinearGradient? sheetGradient,
    LinearGradient? adminSheetGradient,
  }) => JhyPalette(
    background: background ?? this.background,
    surface: surface ?? this.surface,
    raised: raised ?? this.raised,
    border: border ?? this.border,
    text: text ?? this.text,
    emphasis: emphasis ?? this.emphasis,
    muted: muted ?? this.muted,
    subtle: subtle ?? this.subtle,
    secondaryText: secondaryText ?? this.secondaryText,
    divider: divider ?? this.divider,
    inputFill: inputFill ?? this.inputFill,
    inputHint: inputHint ?? this.inputHint,
    authBackground: authBackground ?? this.authBackground,
    authLabel: authLabel ?? this.authLabel,
    authHint: authHint ?? this.authHint,
    authBorder: authBorder ?? this.authBorder,
    accountDivider: accountDivider ?? this.accountDivider,
    overlayBorder: overlayBorder ?? this.overlayBorder,
    navSurface: navSurface ?? this.navSurface,
    navIcon: navIcon ?? this.navIcon,
    bannerSurface: bannerSurface ?? this.bannerSurface,
    bannerBorder: bannerBorder ?? this.bannerBorder,
    bannerShadow: bannerShadow ?? this.bannerShadow,
    tabMuted: tabMuted ?? this.tabMuted,
    adminTabMuted: adminTabMuted ?? this.adminTabMuted,
    adminBorder: adminBorder ?? this.adminBorder,
    avatarSurface: avatarSurface ?? this.avatarSurface,
    floorSurface: floorSurface ?? this.floorSurface,
    floorLabel: floorLabel ?? this.floorLabel,
    mapEmpty: mapEmpty ?? this.mapEmpty,
    mapUnlinked: mapUnlinked ?? this.mapUnlinked,
    mapOnStatus: mapOnStatus ?? this.mapOnStatus,
    sheetBorder: sheetBorder ?? this.sheetBorder,
    adminSheetBorder: adminSheetBorder ?? this.adminSheetBorder,
    sheetClose: sheetClose ?? this.sheetClose,
    reportDisabledFill: reportDisabledFill ?? this.reportDisabledFill,
    errorSoft: errorSoft ?? this.errorSoft,
    disabledFill: disabledFill ?? this.disabledFill,
    disabledText: disabledText ?? this.disabledText,
    alertDisabledFill: alertDisabledFill ?? this.alertDisabledFill,
    alertDisabledText: alertDisabledText ?? this.alertDisabledText,
    alertEnabledFill: alertEnabledFill ?? this.alertEnabledFill,
    alertEnabledText: alertEnabledText ?? this.alertEnabledText,
    brandText: brandText ?? this.brandText,
    chipTintText: chipTintText ?? this.chipTintText,
    greenText: greenText ?? this.greenText,
    cyanText: cyanText ?? this.cyanText,
    redText: redText ?? this.redText,
    badgeBorder: badgeBorder ?? this.badgeBorder,
    noticeDivider: noticeDivider ?? this.noticeDivider,
    authIcon: authIcon ?? this.authIcon,
    authSheetBorder: authSheetBorder ?? this.authSheetBorder,
    alertEnabledBorder: alertEnabledBorder ?? this.alertEnabledBorder,
    switchOn: switchOn ?? this.switchOn,
    switchOff: switchOff ?? this.switchOff,
    favorite: favorite ?? this.favorite,
    sheetGradient: sheetGradient ?? this.sheetGradient,
    adminSheetGradient: adminSheetGradient ?? this.adminSheetGradient,
  );

  @override
  JhyPalette lerp(JhyPalette? other, double t) {
    if (other == null) return this;
    return JhyPalette(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      raised: Color.lerp(raised, other.raised, t)!,
      border: Color.lerp(border, other.border, t)!,
      text: Color.lerp(text, other.text, t)!,
      emphasis: Color.lerp(emphasis, other.emphasis, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      subtle: Color.lerp(subtle, other.subtle, t)!,
      secondaryText: Color.lerp(secondaryText, other.secondaryText, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      inputFill: Color.lerp(inputFill, other.inputFill, t)!,
      inputHint: Color.lerp(inputHint, other.inputHint, t)!,
      authBackground: Color.lerp(authBackground, other.authBackground, t)!,
      authLabel: Color.lerp(authLabel, other.authLabel, t)!,
      authHint: Color.lerp(authHint, other.authHint, t)!,
      authBorder: Color.lerp(authBorder, other.authBorder, t)!,
      accountDivider: Color.lerp(accountDivider, other.accountDivider, t)!,
      overlayBorder: Color.lerp(overlayBorder, other.overlayBorder, t)!,
      navSurface: Color.lerp(navSurface, other.navSurface, t)!,
      navIcon: Color.lerp(navIcon, other.navIcon, t)!,
      bannerSurface: Color.lerp(bannerSurface, other.bannerSurface, t)!,
      bannerBorder: Color.lerp(bannerBorder, other.bannerBorder, t)!,
      bannerShadow: Color.lerp(bannerShadow, other.bannerShadow, t)!,
      tabMuted: Color.lerp(tabMuted, other.tabMuted, t)!,
      adminTabMuted: Color.lerp(adminTabMuted, other.adminTabMuted, t)!,
      adminBorder: Color.lerp(adminBorder, other.adminBorder, t)!,
      avatarSurface: Color.lerp(avatarSurface, other.avatarSurface, t)!,
      floorSurface: Color.lerp(floorSurface, other.floorSurface, t)!,
      floorLabel: Color.lerp(floorLabel, other.floorLabel, t)!,
      mapEmpty: Color.lerp(mapEmpty, other.mapEmpty, t)!,
      mapUnlinked: Color.lerp(mapUnlinked, other.mapUnlinked, t)!,
      mapOnStatus: Color.lerp(mapOnStatus, other.mapOnStatus, t)!,
      sheetBorder: Color.lerp(sheetBorder, other.sheetBorder, t)!,
      adminSheetBorder: Color.lerp(
        adminSheetBorder,
        other.adminSheetBorder,
        t,
      )!,
      sheetClose: Color.lerp(sheetClose, other.sheetClose, t)!,
      reportDisabledFill: Color.lerp(
        reportDisabledFill,
        other.reportDisabledFill,
        t,
      )!,
      errorSoft: Color.lerp(errorSoft, other.errorSoft, t)!,
      disabledFill: Color.lerp(disabledFill, other.disabledFill, t)!,
      disabledText: Color.lerp(disabledText, other.disabledText, t)!,
      alertDisabledFill: Color.lerp(
        alertDisabledFill,
        other.alertDisabledFill,
        t,
      )!,
      alertDisabledText: Color.lerp(
        alertDisabledText,
        other.alertDisabledText,
        t,
      )!,
      alertEnabledFill: Color.lerp(
        alertEnabledFill,
        other.alertEnabledFill,
        t,
      )!,
      alertEnabledText: Color.lerp(
        alertEnabledText,
        other.alertEnabledText,
        t,
      )!,
      brandText: Color.lerp(brandText, other.brandText, t)!,
      chipTintText: Color.lerp(chipTintText, other.chipTintText, t)!,
      greenText: Color.lerp(greenText, other.greenText, t)!,
      cyanText: Color.lerp(cyanText, other.cyanText, t)!,
      redText: Color.lerp(redText, other.redText, t)!,
      badgeBorder: Color.lerp(badgeBorder, other.badgeBorder, t)!,
      noticeDivider: Color.lerp(noticeDivider, other.noticeDivider, t)!,
      authIcon: Color.lerp(authIcon, other.authIcon, t)!,
      authSheetBorder: Color.lerp(authSheetBorder, other.authSheetBorder, t)!,
      alertEnabledBorder: Color.lerp(
        alertEnabledBorder,
        other.alertEnabledBorder,
        t,
      )!,
      switchOn: Color.lerp(switchOn, other.switchOn, t)!,
      switchOff: Color.lerp(switchOff, other.switchOff, t)!,
      favorite: Color.lerp(favorite, other.favorite, t)!,
      sheetGradient: LinearGradient.lerp(
        sheetGradient,
        other.sheetGradient,
        t,
      )!,
      adminSheetGradient: LinearGradient.lerp(
        adminSheetGradient,
        other.adminSheetGradient,
        t,
      )!,
    );
  }
}

extension JhyThemeContext on BuildContext {
  JhyPalette get jhy => Theme.of(this).extension<JhyPalette>()!;
}

SystemUiOverlayStyle jhySystemUiOverlayStyle(
  Brightness brightness,
  Color background,
) {
  final iconBrightness = brightness == Brightness.dark
      ? Brightness.light
      : Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: background,
    statusBarBrightness: brightness,
    statusBarIconBrightness: iconBrightness,
    systemNavigationBarColor: background,
    systemNavigationBarIconBrightness: iconBrightness,
  );
}

ThemeData buildJhyTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final palette = isDark ? JhyPalette.dark : JhyPalette.light;
  final scheme = isDark
      ? ColorScheme.dark(
          primary: JhyColors.purple,
          secondary: JhyColors.cyan,
          surface: palette.surface,
          error: JhyColors.red,
          onPrimary: Colors.white,
          onSurface: palette.text,
        )
      : ColorScheme.light(
          primary: JhyColors.purple,
          secondary: palette.cyanText,
          surface: palette.surface,
          surfaceContainerHigh: palette.raised,
          error: palette.redText,
          onPrimary: Colors.white,
          onSurface: palette.text,
          onSurfaceVariant: palette.muted,
          outline: palette.muted,
          outlineVariant: palette.border,
        );
  final base = ThemeData(
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: palette.background,
    extensions: [palette],
    useMaterial3: true,
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        for (final platform in TargetPlatform.values)
          platform: const _JhyPageTransitions(),
      },
    ),
  );
  OutlineInputBorder fieldBorder(Color color) => OutlineInputBorder(
    borderSide: BorderSide(color: color),
    borderRadius: BorderRadius.circular(8),
  );

  final textTheme = base.textTheme.apply(
    bodyColor: palette.text,
    displayColor: palette.text,
    fontFamily: 'Pretendard',
  );
  return base.copyWith(
    textTheme: textTheme,
    appBarTheme: AppBarTheme(
      backgroundColor: palette.background,
      foregroundColor: palette.text,
      elevation: 0,
      centerTitle: true,
      surfaceTintColor: Colors.transparent,
      systemOverlayStyle: jhySystemUiOverlayStyle(
        brightness,
        palette.background,
      ),
      titleTextStyle: TextStyle(
        color: palette.text,
        fontSize: 16,
        fontWeight: FontWeight.w700,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: palette.inputFill,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      hintStyle: TextStyle(color: palette.inputHint, fontSize: 14),
      enabledBorder: fieldBorder(palette.border),
      focusedBorder: fieldBorder(JhyColors.purple),
      errorBorder: fieldBorder(scheme.error),
      focusedErrorBorder: fieldBorder(scheme.error),
    ),
    dividerColor: palette.divider,
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      backgroundColor: scheme.inverseSurface,
      contentTextStyle: textTheme.bodyMedium?.copyWith(
        color: scheme.onInverseSurface,
      ),
      actionTextColor: scheme.inversePrimary,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: isDark ? scheme.surfaceContainerHigh : palette.surface,
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return null;
        return states.contains(WidgetState.selected)
            ? palette.switchOn
            : palette.switchOff;
      }),
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return null;
        return Colors.white;
      }),
    ),
  );
}

class _JhyPageTransitions extends PageTransitionsBuilder {
  const _JhyPageTransitions();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 260);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 220);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final progress = animation.drive(CurveTween(curve: Curves.easeOutCubic));
    return FadeTransition(
      opacity: progress,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(.045, 0),
          end: Offset.zero,
        ).animate(progress),
        child: child,
      ),
    );
  }
}
