import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../app_theme.dart';
import '../mock_app_state.dart';
import 'auth_screens.dart';
import 'home_screen.dart';
import 'my_screens.dart';
import 'notice_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key, this.initialIndex = 1});

  final int initialIndex;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late int _index = widget.initialIndex;
  bool _drawerOpen = false;
  final MockAppState _mockState = MockAppState();

  @override
  void dispose() {
    _mockState.dispose();
    super.dispose();
  }

  void _select(int index) => setState(() {
    _index = index;
    _drawerOpen = false;
  });

  void _openDrawer() => setState(() => _drawerOpen = true);

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      const NoticeScreen(),
      HomeScreen(openDrawer: _openDrawer, userState: _mockState),
      MyScreen(
        openDrawer: _openDrawer,
        userState: _mockState,
        onLogout: () => Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
          (_) => false,
        ),
      ),
      SettingsScreen(openDrawer: _openDrawer, userState: _mockState),
    ];

    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final canvasWidth = constraints.maxWidth.clamp(0.0, 393.0);
          return Center(
            child: SizedBox(
              width: canvasWidth,
              height: constraints.maxHeight,
              child: Stack(
                children: [
                  const Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    height: 44,
                    child: FigmaStatusBar(),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 44,
                    bottom: _index == 2 || _index == 3 ? 122 : 0,
                    child: IndexedStack(index: _index, children: pages),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 32,
                    child: Center(
                      child: JhyBottomNav(index: _index, onSelect: _select),
                    ),
                  ),
                  const Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: 32,
                    child: FigmaHomeIndicator(),
                  ),
                  if (_drawerOpen) ...[
                    Positioned.fill(
                      child: GestureDetector(
                        onTap: () => setState(() => _drawerOpen = false),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
                          child: ColoredBox(
                            color: Colors.black.withValues(alpha: .48),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      top: 0,
                      bottom: 0,
                      width: 178,
                      child: _JhyDrawer(
                        selected: _index,
                        onClose: () => setState(() => _drawerOpen = false),
                        onSelect: _select,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class FigmaStatusBar extends StatelessWidget {
  const FigmaStatusBar({super.key});

  @override
  Widget build(BuildContext context) {
    final hasNativeStatusBar = MediaQuery.paddingOf(context).top > 0;
    if (hasNativeStatusBar) return const SizedBox.expand();
    return Stack(
      children: [
        Positioned(
          left: 34,
          top: 14,
          width: 28.4,
          height: 11,
          child: SvgPicture.asset('assets/figma/status_time.svg'),
        ),
        Positioned(
          right: 55,
          top: 14,
          width: 17,
          height: 11,
          child: SvgPicture.asset('assets/figma/status_network.svg'),
        ),
        Positioned(
          right: 34,
          top: 14,
          width: 15.3,
          height: 11,
          child: SvgPicture.asset('assets/figma/status_wifi.svg'),
        ),
        Positioned(
          right: 8,
          top: 13,
          width: 22,
          height: 11.3,
          child: SvgPicture.asset('assets/figma/status_battery.svg'),
        ),
      ],
    );
  }
}

class FigmaHomeIndicator extends StatelessWidget {
  const FigmaHomeIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.paddingOf(context).bottom > 0) {
      return const SizedBox.expand();
    }
    return Center(
      child: Container(
        width: 134,
        height: 5,
        margin: const EdgeInsets.only(top: 18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(100),
        ),
      ),
    );
  }
}

class JhyBottomNav extends StatelessWidget {
  const JhyBottomNav({
    required this.index,
    required this.onSelect,
    super.key,
    this.compact = false,
  });

  final int index;
  final ValueChanged<int> onSelect;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final height = compact ? 59.755 : 74.0;
    final width = compact ? 281.818 : 349.0;
    final selectedSize = compact ? 40.375 : 50.0;
    final iconSize = compact ? 24.225 : 30.0;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFF1B1B1B),
        borderRadius: BorderRadius.circular(compact ? 40.375 : 50),
        border: Border.all(color: const Color(0xFF666666), width: .6),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _NavItem(
            asset: 'assets/figma/nav_notifications.svg',
            label: '공지 및 알림',
            selected: index == 0,
            size: selectedSize,
            iconSize: iconSize,
            onTap: () => onSelect(0),
          ),
          _NavItem(
            asset: 'assets/figma/nav_home.svg',
            label: '건조기 현황',
            selected: index == 1,
            size: selectedSize,
            iconSize: iconSize,
            onTap: () => onSelect(1),
          ),
          _NavItem(
            asset: 'assets/figma/nav_profile.svg',
            label: '마이페이지',
            selected: index == 2 || index == 3,
            size: selectedSize,
            iconSize: iconSize,
            onTap: () => onSelect(2),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.asset,
    required this.label,
    required this.selected,
    required this.size,
    required this.iconSize,
    required this.onTap,
  });

  final String asset;
  final String label;
  final bool selected;
  final double size;
  final double iconSize;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      selected: selected,
      button: true,
      child: InkResponse(
        onTap: onTap,
        radius: 30,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: selected ? JhyColors.purple : Colors.transparent,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: SvgPicture.asset(asset, width: iconSize, height: iconSize),
        ),
      ),
    );
  }
}

class _JhyDrawer extends StatelessWidget {
  const _JhyDrawer({
    required this.selected,
    required this.onClose,
    required this.onSelect,
  });

  final int selected;
  final VoidCallback onClose;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black,
      child: Stack(
        children: [
          Positioned(
            right: 12,
            top: 41,
            width: 24,
            height: 24,
            child: Semantics(
              button: true,
              label: '메뉴 닫기',
              child: InkWell(
                onTap: onClose,
                child: SvgPicture.asset('assets/figma/drawer_close.svg'),
              ),
            ),
          ),
          Positioned(
            left: 16,
            top: 61,
            right: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '안녕하세요',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 4),
                const Text(
                  '황지후님',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 22),
                const Divider(
                  height: 1,
                  thickness: 1,
                  color: Color(0xFF4C4C4C),
                ),
                const SizedBox(height: 19),
                _DrawerLink(
                  label: '마이페이지',
                  selected: selected == 2,
                  onTap: () => onSelect(2),
                ),
                const SizedBox(height: 12),
                _DrawerLink(
                  label: '설정',
                  selected: selected == 3,
                  onTap: () => onSelect(3),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DrawerLink extends StatelessWidget {
  const _DrawerLink({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 18,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              decoration: selected
                  ? TextDecoration.underline
                  : TextDecoration.none,
              decorationThickness: 2,
            ),
          ),
          const SizedBox(width: 3),
          SvgPicture.asset(
            'assets/figma/chevron_left.svg',
            width: 14,
            height: 14,
          ),
        ],
      ),
    );
  }
}

class ScreenHeader extends StatelessWidget {
  const ScreenHeader({required this.openDrawer, super.key});

  final VoidCallback openDrawer;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 49,
      child: Stack(
        children: [
          Positioned(
            left: 16,
            top: 6,
            width: 36,
            height: 36,
            child: Semantics(
              button: true,
              label: '메뉴 열기',
              child: Tooltip(
                message: '메뉴 열기',
                child: InkWell(
                  onTap: openDrawer,
                  child: SvgPicture.asset('assets/figma/menu.svg'),
                ),
              ),
            ),
          ),
          const Positioned(right: 17, top: 8, child: JhyWordmark()),
        ],
      ),
    );
  }
}

class JhyWordmark extends StatelessWidget {
  const JhyWordmark({super.key});

  @override
  Widget build(BuildContext context) => const Text(
    'J.H.Y',
    style: TextStyle(
      fontFamily: 'NotoSansKR',
      fontSize: 27,
      height: 1,
      fontWeight: FontWeight.w700,
      letterSpacing: -1.2,
      color: Colors.white,
    ),
  );
}
