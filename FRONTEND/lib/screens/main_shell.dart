import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../app_theme.dart';
import '../core/app_services.dart';
import '../core/live_app_state.dart';
import '../core/session.dart';
import '../widgets.dart';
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
  static const _settingsIndex = 3;
  static const _homeIndex = 1;

  late int _index = widget.initialIndex;
  int _previousTab = _homeIndex;
  final _dryerFocusRequest = ValueNotifier<DryerRef?>(null);
  LiveAppState? _state;
  Session? _session;

  /// 서버 상태·구독·알림함을 담은 앱 상태.
  LiveAppState get _mockState => _state!;

  void _onStateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_state != null) return;
    _state = AppScope.of(context).state..addListener(_onStateChanged);
    // 프로필에서 성별을 바꾸면 보이는 세탁실이 바뀌어야 한다.
    _session = AppScope.of(context).session..addListener(_onStateChanged);
    // 화면이 열려 있는 동안 서버 상태를 계속 조회한다.
    _state!.startPolling();
  }

  @override
  void dispose() {
    _state?.removeListener(_onStateChanged);
    _session?.removeListener(_onStateChanged);
    _state?.stopPolling();
    _dryerFocusRequest.dispose();
    super.dispose();
  }

  void _select(int index) {
    if (_index == index) return;
    setState(() {
      if (index == _settingsIndex) _previousTab = _index;
      _index = index;
    });
  }

  void _openSettings() => _select(_settingsIndex);

  void _closeSettings() => _select(_previousTab);

  void _openDryer(DryerRef dryer) {
    _select(_homeIndex);
    _dryerFocusRequest.value = dryer;
  }

  @override
  Widget build(BuildContext context) {
    final isSettings = _index == _settingsIndex;
    final footerHeight = jhyFooterHeight(context);
    final navBottom = jhyNavBottom(context);
    final pages = <Widget>[
      NoticeScreen(userState: _mockState, openDrawer: _openSettings),
      HomeScreen(
        openDrawer: _openSettings,
        userState: _mockState,
        focusRequest: _dryerFocusRequest,
        reserveBottomNav: true,
        gender: _session?.user?.gender,
      ),
      MyScreen(
        openDrawer: _openSettings,
        userState: _mockState,
        onLogout: () => AppScope.of(context).session.logout(),
        onOpenDryer: _openDryer,
      ),
      SettingsScreen(
        openDrawer: _closeSettings,
        userState: _mockState,
        onSelectTab: _select,
      ),
    ];

    return PopScope(
      canPop: !isSettings,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && isSettings) _closeSettings();
      },
      child: Scaffold(
        body: LayoutBuilder(
          builder: (context, constraints) {
            // 폰 폭 전체를 쓴다. 태블릿처럼 아주 넓으면 가운데에 폰 폭만큼만 쓴다.
            final canvasWidth = constraints.maxWidth.clamp(
              0.0,
              DesignCanvas.width * DesignCanvas.maxScale,
            );
            // 실제 폰은 시스템 상태 표시줄 높이만큼, 상태 표시줄이 없는 미리보기·테스트는 44만큼 비운다.
            final systemTop = MediaQuery.viewPaddingOf(context).top;
            final statusBar = systemTop > 0 ? systemTop : 44.0;
            return Center(
              child: SizedBox(
                width: canvasWidth,
                height: constraints.maxHeight,
                child: Stack(
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      height: statusBar,
                      child: const FigmaStatusBar(),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      top: statusBar,
                      bottom: 0,
                      child: JhyTabPages(index: _index, pages: pages),
                    ),
                    if (_index == 0)
                      Positioned(
                        left: 12,
                        top: statusBar,
                        width: 44,
                        height: 44,
                        child: _HeaderAction(onPressed: _openSettings),
                      ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: AnimatedSwitcher(
                        duration: jhyMotion(context, 240),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        layoutBuilder: (current, previous) => Stack(
                          alignment: Alignment.bottomCenter,
                          children: [
                            for (final child in previous)
                              ExcludeSemantics(
                                child: IgnorePointer(child: child),
                              ),
                            if (current != null)
                              current
                            else
                              const SizedBox.shrink(),
                          ],
                        ),
                        transitionBuilder: (child, animation) =>
                            SlideTransition(
                              position: Tween(
                                begin: const Offset(0, 1),
                                end: Offset.zero,
                              ).animate(animation),
                              child: child,
                            ),
                        child: isSettings
                            ? null
                            : JhyFloatingNav(
                                bottom: navBottom,
                                child: JhyBottomNav(
                                  index: _index,
                                  onSelect: _select,
                                  hasUnread: _mockState.unreadCount > 0,
                                ),
                              ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: footerHeight,
                      child: const FigmaHomeIndicator(),
                    ),
                    Positioned(
                      left: 12,
                      right: 12,
                      top: statusBar + 6,
                      child: AnimatedSwitcher(
                        duration: jhyMotion(context, 260),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        layoutBuilder: (current, previous) => Stack(
                          children: [
                            for (final child in previous)
                              ExcludeSemantics(
                                child: IgnorePointer(child: child),
                              ),
                            ?current,
                          ],
                        ),
                        transitionBuilder: (child, animation) =>
                            SlideTransition(
                              position: Tween(
                                begin: const Offset(0, -.36),
                                end: Offset.zero,
                              ).animate(animation),
                              child: FadeTransition(
                                opacity: animation,
                                child: child,
                              ),
                            ),
                        child: _mockState.banner == null
                            ? const SizedBox.shrink()
                            : KhjNotificationBanner(
                                key: ObjectKey(_mockState.banner),
                                notification: _mockState.banner!,
                                onDismiss: _mockState.dismissBanner,
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

double jhyFooterHeight(BuildContext context) {
  final inset = MediaQuery.viewPaddingOf(context).bottom;
  return inset > 0 ? inset : 32;
}

double jhyNavBottom(BuildContext context) =>
    jhyFooterHeight(context) +
    (MediaQuery.viewPaddingOf(context).bottom > 0 ? 8 : 0);

double jhyNavClearance(BuildContext context) =>
    jhyNavBottom(context) + JhyBottomNav.standardHeight + 16;

class JhyFloatingNav extends StatelessWidget {
  const JhyFloatingNav({required this.bottom, required this.child, super.key});

  final double bottom;
  final Widget child;

  // 흐림 영역을 화면 폭 전체로 깐다. 메뉴 폭만큼만 깔면 밝은 시트 위에서
  // 네모난 경계가 보인다.
  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.bottomCenter,
    children: [
      const SizedBox(width: double.infinity),
      Positioned.fill(
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  context.jhy.background.withValues(alpha: 0),
                  context.jhy.background.withValues(alpha: .36),
                  context.jhy.background.withValues(alpha: .82),
                ],
                stops: const [0, .44, 1],
              ),
            ),
          ),
        ),
      ),
      Padding(padding: EdgeInsets.fromLTRB(8, 20, 8, bottom), child: child),
    ],
  );
}

/// Lazily mounts each page and keeps its scroll and local state between visits.
class JhyTabPages extends StatefulWidget {
  const JhyTabPages({required this.index, required this.pages, super.key});

  final int index;
  final List<Widget> pages;

  @override
  State<JhyTabPages> createState() => _JhyTabPagesState();
}

class _JhyTabPagesState extends State<JhyTabPages>
    with SingleTickerProviderStateMixin {
  final _visited = <int>{};

  /// 바뀌기 전 탭. 새 탭이 나타나는 동안 함께 흐려지며 사라진다.
  int? _previous;
  late final _entry =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 240),
        value: 1,
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed && _previous != null) {
          setState(() => _previous = null);
        }
      });
  late final _curve = _entry.drive(CurveTween(curve: Curves.easeOutCubic));

  @override
  void didUpdateWidget(JhyTabPages oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.index != oldWidget.index) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _previous = null;
        _entry.value = 1;
      } else {
        _previous = oldWidget.index;
        _entry.forward(from: 0);
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) _entry.value = 1;
  }

  @override
  void dispose() {
    _entry.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _visited.add(widget.index);
    return AnimatedBuilder(
      animation: _curve,
      builder: (context, _) {
        final t = _curve.value;
        Widget page(int i) {
          final current = i == widget.index;
          final leaving = i == _previous;
          final opacity = current ? t : (leaving ? 1 - t : 0.0);
          return Offstage(
            key: ValueKey(i),
            offstage: !current && !leaving,
            child: TickerMode(
              enabled: current,
              child: IgnorePointer(
                ignoring: !current,
                child: Opacity(
                  opacity: opacity,
                  child: Transform.translate(
                    offset: Offset(0, current ? 6 * (1 - t) : 0),
                    child: widget.pages[i],
                  ),
                ),
              ),
            ),
          );
        }

        return Stack(
          fit: StackFit.expand,
          children: [
            for (var i = 0; i < widget.pages.length; i++)
              if (_visited.contains(i)) page(i) else const SizedBox.shrink(),
          ],
        );
      },
    );
  }
}

class FigmaStatusBar extends StatelessWidget {
  const FigmaStatusBar({super.key});

  @override
  Widget build(BuildContext context) {
    final hasNativeStatusBar = MediaQuery.viewPaddingOf(context).top > 0;
    if (hasNativeStatusBar) return const SizedBox.expand();
    final statusIconFilter = Theme.of(context).brightness == Brightness.light
        ? ColorFilter.mode(context.jhy.emphasis, BlendMode.srcIn)
        : null;
    return Stack(
      children: [
        Positioned(
          left: 34,
          top: 14,
          width: 28.4,
          height: 11,
          child: SvgPicture.asset(
            'assets/figma/status_time.svg',
            colorFilter: statusIconFilter,
          ),
        ),
        Positioned(
          right: 55,
          top: 14,
          width: 17,
          height: 11,
          child: SvgPicture.asset(
            'assets/figma/status_network.svg',
            colorFilter: statusIconFilter,
          ),
        ),
        Positioned(
          right: 34,
          top: 14,
          width: 15.3,
          height: 11,
          child: SvgPicture.asset(
            'assets/figma/status_wifi.svg',
            colorFilter: statusIconFilter,
          ),
        ),
        Positioned(
          right: 8,
          top: 13,
          width: 22,
          height: 11.3,
          child: SvgPicture.asset(
            'assets/figma/status_battery.svg',
            colorFilter: statusIconFilter,
          ),
        ),
      ],
    );
  }
}

class FigmaHomeIndicator extends StatelessWidget {
  const FigmaHomeIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    // padding은 키보드가 뜨면 0이 되어 가짜 막대가 실제 막대와 겹친다.
    // 키보드와 무관한 viewPadding으로 실제 홈 막대 유무를 판단한다.
    if (MediaQuery.viewPaddingOf(context).bottom > 0) {
      return const SizedBox.expand();
    }
    return Center(
      child: Container(
        width: 134,
        height: 5,
        margin: const EdgeInsets.only(top: 18),
        decoration: BoxDecoration(
          color: context.jhy.emphasis,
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
    this.hasUnread = false,
  });

  final int index;
  final ValueChanged<int> onSelect;
  final bool compact;
  final bool hasUnread;

  static const standardHeight = 74.0;

  @override
  Widget build(BuildContext context) {
    final height = compact ? 59.755 : standardHeight;
    final width = compact ? 281.818 : 349.0;
    final selectedSize = compact ? 40.375 : 50.0;
    final iconSize = compact ? 24.225 : 30.0;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: context.jhy.navSurface,
        borderRadius: BorderRadius.circular(compact ? 40.375 : 50),
        border: Border.all(color: context.jhy.overlayBorder, width: .6),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            alignment: Alignment((index.clamp(0, 2) - 1).toDouble(), 0),
            // The full-width row and this alignment share three equal slots.
            duration: jhyMotion(context, 240),
            curve: Curves.easeOutCubic,
            child: FractionallySizedBox(
              widthFactor: 1 / 3,
              child: Center(
                child: Container(
                  width: selectedSize,
                  height: selectedSize,
                  decoration: const BoxDecoration(
                    color: JhyColors.purple,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: Row(
              children: [
                for (final (item, asset, label) in const [
                  (0, 'nav_notifications', '공지 및 알림'),
                  (1, 'nav_home', '건조기 현황'),
                  (2, 'nav_profile', '마이페이지'),
                ])
                  Expanded(
                    child: Center(
                      child: _NavItem(
                        asset: 'assets/figma/$asset.svg',
                        label: label,
                        selected: index == item,
                        size: selectedSize,
                        iconSize: iconSize,
                        hasUnread: item == 0 && hasUnread,
                        onTap: () => onSelect(item),
                      ),
                    ),
                  ),
              ],
            ),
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
    required this.hasUnread,
    required this.onTap,
  });

  final String asset;
  final String label;
  final bool selected;
  final double size;
  final double iconSize;
  final bool hasUnread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      selected: selected,
      value: hasUnread ? '읽지 않은 알림 있음' : null,
      button: true,
      child: PressableScale(
        onTap: onTap,
        child: SizedBox.square(
          dimension: size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              TweenAnimationBuilder<Color?>(
                duration: jhyMotion(context, 220),
                curve: Curves.easeOutCubic,
                tween: ColorTween(
                  end: selected ? Colors.white : context.jhy.navIcon,
                ),
                builder: (context, color, _) => SvgPicture.asset(
                  asset,
                  width: iconSize,
                  height: iconSize,
                  colorFilter: ColorFilter.mode(color!, BlendMode.srcIn),
                ),
              ),
              if (hasUnread)
                Positioned(
                  top: 5,
                  right: 5,
                  child: DecoratedBox(
                    key: const Key('unreadNotificationDot'),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: JhyColors.purple,
                      border: Border.all(
                        color: selected ? Colors.white : context.jhy.navSurface,
                      ),
                    ),
                    child: const SizedBox.square(dimension: 9),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class ScreenHeader extends StatelessWidget {
  const ScreenHeader({
    required this.openDrawer,
    super.key,
    this.showBack = false,
  });

  final VoidCallback openDrawer;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 49,
      child: Stack(
        children: [
          Positioned(
            left: 12,
            top: 0,
            width: showBack ? 48 : 44,
            height: showBack ? 48 : 44,
            child: _HeaderAction(onPressed: openDrawer, showBack: showBack),
          ),
          const Positioned(right: 17, top: 8, child: JhyWordmark()),
        ],
      ),
    );
  }
}

class _HeaderAction extends StatelessWidget {
  const _HeaderAction({required this.onPressed, this.showBack = false});

  final VoidCallback onPressed;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    final label = showBack ? '뒤로 가기' : '설정';
    return Semantics(
      label: label,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: IconButton(
          onPressed: onPressed,
          icon: Icon(
            showBack
                ? Icons.arrow_back_ios_new_rounded
                : Icons.settings_outlined,
            color: context.jhy.emphasis,
            size: showBack ? 24 : 27,
          ),
        ),
      ),
    );
  }
}

/// K.H.J 워드마크의 두 점은 브랜드 보라색을 사용한다.
class JhyWordmark extends StatelessWidget {
  const JhyWordmark({super.key, this.fontSize = 27});

  final double fontSize;

  @override
  Widget build(BuildContext context) {
    const dot = TextSpan(
      text: '.',
      style: TextStyle(color: JhyColors.purple),
    );
    return Text.rich(
      const TextSpan(
        children: [
          TextSpan(text: 'K'),
          dot,
          TextSpan(text: 'H'),
          dot,
          TextSpan(text: 'J'),
        ],
      ),
      semanticsLabel: 'K.H.J',
      style: TextStyle(
        fontFamily: 'NotoSansKR',
        fontSize: fontSize,
        height: 1,
        fontWeight: FontWeight.w700,
        // 27pt에서 -1.2. 작은 배지에서도 점이 묻히지 않게 크기에 비례시킨다.
        letterSpacing: fontSize * -.044,
        color: context.jhy.emphasis,
      ),
    );
  }
}

/// 앱 아이콘 모양의 작은 K.H.J 배지(알림 배너 왼쪽).
class KhjAppBadge extends StatelessWidget {
  const KhjAppBadge({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: context.jhy.background,
      borderRadius: BorderRadius.circular(size * .275),
      border: Border.all(color: context.jhy.badgeBorder),
    ),
    child: JhyWordmark(fontSize: size * .28),
  );
}

/// 화면 위에서 내려오는 알림 배너(소개 영상의 헤드업 알림).
class KhjNotificationBanner extends StatelessWidget {
  const KhjNotificationBanner({
    required this.notification,
    required this.onDismiss,
    super.key,
  });

  final KhjNotification notification;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final subtitle = notification.subtitle;
    return Semantics(
      liveRegion: true,
      label: 'K.H.J 건조기 알림',
      child: GestureDetector(
        key: const Key('khjBanner'),
        onTap: onDismiss,
        onVerticalDragEnd: (_) => onDismiss(),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
          decoration: BoxDecoration(
            color: context.jhy.bannerSurface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: context.jhy.bannerBorder),
            boxShadow: [
              BoxShadow(
                color: context.jhy.bannerShadow,
                blurRadius: 34,
                offset: Offset(0, 14),
              ),
            ],
          ),
          child: Row(
            children: [
              const KhjAppBadge(),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'K.H.J 건조기 알림 · 지금',
                      style: TextStyle(
                        color: context.jhy.muted,
                        fontSize: 11,
                        height: 1.2,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      keepWords(notification.title),
                      style: TextStyle(
                        color: context.jhy.emphasis,
                        fontSize: 15,
                        height: 1.25,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        keepWords(subtitle),
                        style: TextStyle(
                          color: context.jhy.muted,
                          fontSize: 12,
                          height: 1.25,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
