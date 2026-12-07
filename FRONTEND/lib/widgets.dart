import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'core/api_client.dart';
import 'core/models.dart';
import 'core/time.dart';

class JhyBrand extends StatelessWidget {
  const JhyBrand({super.key, this.small = false});

  final bool small;

  @override
  Widget build(BuildContext context) {
    return Text(
      'K.H.J',
      style: TextStyle(
        color: small ? JhyColors.purple : context.jhy.text,
        fontSize: small ? 14 : 28,
        fontWeight: FontWeight.w900,
        letterSpacing: -1.2,
      ),
    );
  }
}

class JhyPrimaryButton extends StatelessWidget {
  const JhyPrimaryButton({
    required this.label,
    required this.onPressed,
    super.key,
    this.enabled = true,
  });

  final String label;
  final VoidCallback onPressed;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: PressableScale(
        enabled: enabled,
        child: FilledButton(
          onPressed: enabled ? onPressed : null,
          style: FilledButton.styleFrom(
            backgroundColor: JhyColors.purple,
            disabledBackgroundColor: context.jhy.disabledFill,
            foregroundColor: Colors.white,
            disabledForegroundColor: context.jhy.disabledText,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            textStyle: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
          child: Text(label),
        ),
      ),
    );
  }
}

class JhyField extends StatefulWidget {
  const JhyField({
    required this.label,
    required this.hint,
    required this.controller,
    super.key,
    this.obscure = false,
    this.keyboardType,
    this.validator,
    this.fieldKey,
    this.onChanged,
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final bool obscure;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;
  final Key? fieldKey;
  final ValueChanged<String>? onChanged;

  @override
  State<JhyField> createState() => _JhyFieldState();
}

class _JhyFieldState extends State<JhyField> {
  late bool _obscure = widget.obscure;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.label,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        TextFormField(
          key: widget.fieldKey,
          controller: widget.controller,
          onChanged: widget.onChanged,
          keyboardType: widget.keyboardType,
          obscureText: _obscure,
          validator: widget.validator,
          style: const TextStyle(fontSize: 14),
          decoration: InputDecoration(
            hintText: widget.hint,
            suffixIcon: widget.obscure
                ? PasswordEyeButton(
                    obscured: _obscure,
                    color: context.jhy.muted,
                    onPressed: () => setState(() => _obscure = !_obscure),
                  )
                : null,
          ),
        ),
      ],
    );
  }
}

/// 비밀번호 보기/숨기기 버튼. 아이콘은 작게(18) 두고 누르는 영역만 40으로 잡는다.
class PasswordEyeButton extends StatelessWidget {
  const PasswordEyeButton({
    super.key,
    required this.obscured,
    required this.onPressed,
    this.color,
  });

  final bool obscured;
  final VoidCallback onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: obscured ? '비밀번호 보기' : '비밀번호 숨기기',
    onPressed: onPressed,
    iconSize: 18,
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints.tightFor(width: 40, height: 40),
    icon: Icon(
      obscured ? Icons.visibility_off_outlined : Icons.visibility_outlined,
      color: color ?? context.jhy.muted,
    ),
  );
}

class SectionIntro extends StatelessWidget {
  const SectionIntro({
    required this.eyebrow,
    required this.title,
    super.key,
    this.description,
  });

  final String eyebrow;
  final String title;
  final String? description;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          eyebrow,
          style: const TextStyle(
            color: JhyColors.purple,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          title,
          style: const TextStyle(
            fontSize: 25,
            height: 1.3,
            fontWeight: FontWeight.w800,
            letterSpacing: -1,
          ),
        ),
        if (description != null) ...[
          const SizedBox(height: 10),
          Text(
            description!,
            style: TextStyle(
              color: context.jhy.muted,
              fontSize: 13,
              height: 1.5,
            ),
          ),
        ],
      ],
    );
  }
}

Duration jhyMotion(BuildContext context, int milliseconds) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : Duration(milliseconds: milliseconds);

/// Observes the pointer without entering the gesture arena when a button owns the tap.
class PressableScale extends StatefulWidget {
  const PressableScale({
    required this.child,
    this.onTap,
    this.enabled = true,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;
  final bool enabled;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  int? _pointer;

  void _release(PointerEvent event) {
    if (event.pointer == _pointer) setState(() => _pointer = null);
  }

  @override
  Widget build(BuildContext context) {
    final duration = jhyMotion(context, 180);
    final child = widget.onTap == null
        ? widget.child
        : InkWell(
            onTap: widget.enabled ? widget.onTap : null,
            child: widget.child,
          );
    final active = widget.enabled && duration != Duration.zero;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: active
          ? (event) {
              if (_pointer == null) setState(() => _pointer = event.pointer);
            }
          : null,
      onPointerMove: (event) {
        final bounds = Offset.zero & context.size!;
        if (!bounds.contains(event.localPosition)) _release(event);
      },
      onPointerUp: _release,
      onPointerCancel: _release,
      child: AnimatedScale(
        scale: active && _pointer != null ? .97 : 1,
        duration: duration,
        curve: Curves.easeOutCubic,
        child: child,
      ),
    );
  }
}

Widget jhyFadeScale(
  Widget child,
  Animation<double> animation, {
  double start = .95,
}) => FadeTransition(
  opacity: animation,
  child: ScaleTransition(
    scale: Tween(begin: start, end: 1.0).animate(animation),
    child: child,
  ),
);

class JhyValueTransition extends StatelessWidget {
  const JhyValueTransition({required this.child, this.scale = true, super.key});

  final Widget child;
  final bool scale;

  @override
  Widget build(BuildContext context) {
    final duration = jhyMotion(context, 200);
    if (duration == Duration.zero) return child;
    return AnimatedSwitcher(
      duration: duration,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => scale
          ? jhyFadeScale(child, animation, start: .95)
          : FadeTransition(opacity: animation, child: child),
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.center,
        children: [
          for (final child in previous)
            ExcludeSemantics(child: IgnorePointer(child: child)),
          ?current,
        ],
      ),
      child: child,
    );
  }
}

/// One shared entrance clock keeps rows built later by a lazy list at rest.
class JhyListEntrance extends StatefulWidget {
  const JhyListEntrance({required this.child, super.key});

  final Widget child;

  @override
  State<JhyListEntrance> createState() => _JhyListEntranceState();
}

class _JhyListEntranceState extends State<JhyListEntrance>
    with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _animation.value = 1;
    } else if (!_started) {
      _animation.forward();
    }
    _started = true;
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _EntranceClock(animation: _animation, child: widget.child);
}

class _EntranceClock extends InheritedWidget {
  const _EntranceClock({required this.animation, required super.child});

  final Animation<double> animation;

  @override
  bool updateShouldNotify(_EntranceClock oldWidget) =>
      animation != oldWidget.animation;
}

class JhyEntranceRow extends StatelessWidget {
  const JhyEntranceRow({required this.index, required this.child, super.key});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final clock = context.dependOnInheritedWidgetOfExactType<_EntranceClock>();
    if (clock == null || index > 4) return child;
    final delay = index * 35;
    final animation = clock.animation.drive(
      CurveTween(
        curve: Interval(
          delay / 320,
          (delay + 180) / 320,
          curve: Curves.easeOutCubic,
        ),
      ),
    );
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) => Opacity(
        opacity: animation.value,
        child: Transform.translate(
          offset: Offset(0, 8 * (1 - animation.value)),
          child: child,
        ),
      ),
    );
  }
}

Future<T?> showJhyDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color barrierColor = Colors.black54,
}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  final themes = InheritedTheme.capture(from: context, to: navigator.context);
  return navigator.push(
    RawDialogRoute<T>(
      barrierDismissible: barrierDismissible,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: barrierColor,
      traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop,
      transitionDuration: jhyMotion(context, 220),
      pageBuilder: (_, _, _) =>
          themes.wrap(SafeArea(child: Builder(builder: builder))),
      transitionBuilder: (context, animation, _, child) =>
          MediaQuery.disableAnimationsOf(context)
          ? child
          : jhyFadeScale(
              child,
              animation.drive(CurveTween(curve: Curves.easeOutCubic)),
            ),
    ),
  );
}

ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showJhySnackBar(
  BuildContext context,
  SnackBar snackBar,
) => ScaffoldMessenger.of(context).showSnackBar(
  snackBar,
  snackBarAnimationStyle: MediaQuery.disableAnimationsOf(context)
      ? AnimationStyle.noAnimation
      : const AnimationStyle(
          duration: Duration(milliseconds: 220),
          reverseDuration: Duration(milliseconds: 180),
        ),
);

/// The transition theme controls appearance; the route also removes its delay
/// when the device requests reduced motion.
class JhyPageRoute<T> extends MaterialPageRoute<T> {
  JhyPageRoute({required BuildContext context, required super.builder})
    : _reduceMotion = MediaQuery.disableAnimationsOf(context);

  final bool _reduceMotion;

  @override
  Duration get transitionDuration =>
      _reduceMotion ? Duration.zero : super.transitionDuration;

  @override
  Duration get reverseTransitionDuration =>
      _reduceMotion ||
          (navigator != null &&
              MediaQuery.disableAnimationsOf(navigator!.context))
      ? Duration.zero
      : super.reverseTransitionDuration;
}

/// 공지 사진. 서버에서 받아 보여 주고, 받지 못하면 자리를 차지하지 않는다.
/// [url]은 서버가 준 image_url(서버 기준 경로)이다.
class NoticeImage extends StatelessWidget {
  const NoticeImage({
    required this.url,
    super.key,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.radius = 8,
  });

  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final double radius;

  static String absolute(String url) =>
      url.startsWith('http') ? url : '$kBaseUrl$url';

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: Image.network(
      absolute(url),
      width: width,
      height: height,
      fit: fit,
      // 사진이 큰 화면에서도 메모리를 아끼도록 줄여 읽는다.
      cacheWidth: width == null ? 1080 : (width! * 3).round(),
      loadingBuilder: (context, child, progress) => progress == null
          ? child
          : Container(
              width: width,
              height: height ?? 160,
              color: context.jhy.inputFill,
            ),
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    ),
  );
}

/// 공지 내용(사진이 있으면 사진, 그 아래 본문). 공지 목록과 홈 공지 띠가 함께 쓴다.
class NoticeBody extends StatelessWidget {
  const NoticeBody({required this.content, super.key, this.imageUrl});

  final String content;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (imageUrl != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: NoticeImage(
            key: const Key('noticeImage'),
            url: imageUrl!,
            fit: BoxFit.fitWidth,
            radius: 14,
          ),
        ),
      Text(
        content,
        style: TextStyle(fontSize: 15, height: 1.6, color: context.jhy.text),
      ),
    ],
  );
}

/// '고정' 작은 배지(홈에 고정된 공지).
class NoticePinBadge extends StatelessWidget {
  const NoticePinBadge({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: JhyColors.purple.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.push_pin_rounded, size: 11, color: context.jhy.chipTintText),
        const SizedBox(width: 3),
        Text(
          '고정',
          style: TextStyle(
            color: context.jhy.chipTintText,
            fontSize: 11,
            height: 1.1,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

/// 공지 내용 창(공지 탭·홈 공지 띠 공용). 여러 개면 차례로 보여 준다.
Future<void> showNoticeDetail(BuildContext context, List<Notice> notices) =>
    showJhyDialog<void>(
      context: context,
      builder: (dialogContext) => NoticeDetailDialog(notices: notices),
    );

class NoticeDetailDialog extends StatelessWidget {
  const NoticeDetailDialog({required this.notices, super.key});

  final List<Notice> notices;

  @override
  Widget build(BuildContext context) => Dialog(
    key: const Key('noticeDetail'),
    backgroundColor: context.jhy.raised,
    surfaceTintColor: Colors.transparent,
    insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 480),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 24, 22, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (i, notice) in notices.indexed) ...[
                    if (i > 0)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: Divider(
                          height: 1,
                          color: context.jhy.noticeDivider,
                        ),
                      ),
                    if (notice.pinned) ...[
                      const NoticePinBadge(),
                      const SizedBox(height: 10),
                    ],
                    Text(
                      notice.title,
                      style: const TextStyle(
                        fontSize: 20,
                        height: 1.3,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      kstDate(notice.createdAt),
                      style: TextStyle(
                        color: context.jhy.subtle,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 16),
                    NoticeBody(
                      content: notice.content,
                      imageUrl: notice.imageUrl,
                    ),
                  ],
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: SizedBox(
              height: 48,
              child: FilledButton(
                key: const Key('noticeDetailClose'),
                style: FilledButton.styleFrom(
                  backgroundColor: JhyColors.purple,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text(
                  '확인',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

typedef DesignCanvasBuilder =
    Widget Function(BuildContext context, double height, double scale);

/// Figma(폭 393) 좌표로 그린 화면을 폰 화면에 맞춘다(반응형).
///
/// * 폭: 화면 폭에 꼭 맞게 늘리거나 줄인다. 그래서 좁은 폰(갤럭시 S25, 384)이나
///   넓은 폰(412~)에서도 양옆이 비거나 잘리지 않는다. 태블릿·폴드처럼 아주 넓으면
///   [maxScale]까지만 키우고 가운데에 둔다.
/// * 높이: 화면 비율대로 늘린다. [builder]가 받는 height(설계 단위)는 긴 폰일수록 크다.
///   [minHeight]보다 짧은 화면은 전체를 줄여 한 화면에 담는다(양옆이 조금 빈다).
/// * 글자: 고정 좌표 화면이라 폰 글꼴 크기 설정이 커지면 글자가 겹친다. 캔버스 안에서는
///   크게 키우지 않는다(캔버스 자체가 폰 폭에 맞춰 커진다).
class DesignCanvas extends StatelessWidget {
  const DesignCanvas({required this.builder, super.key, this.minHeight = 808});

  static const double width = 393;
  static const double maxScale = 1.3;

  /// 이만큼(설계 단위)까지 짧은 화면은 줄이지 않고 화면 높이를 그대로 쓴다.
  /// 맨 아래는 홈 표시줄 자리라 조금 줄어도 내용이 겹치지 않는다.
  static const double heightSlack = 16;

  final double minHeight;
  final DesignCanvasBuilder builder;

  /// 화면 폭 [maxWidth]에서 설계 단위 1이 몇 논리 픽셀인지(높이가 넉넉할 때).
  static double scaleFor(double maxWidth) =>
      math.min(maxWidth / width, maxScale);

  /// [size] 화면에서 쓰는 (배율, 설계 단위 높이).
  static (double, double) layout(Size size, {double minHeight = 808}) {
    final scale = scaleFor(size.width);
    if (scale <= 0) return (0, minHeight);
    final viewHeight = size.height / scale;
    if (viewHeight >= minHeight - heightSlack) return (scale, viewHeight);
    // 짧은 화면: 한 화면에 다 담도록 높이 기준으로 줄인다.
    return (size.height / minHeight, minHeight);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (!constraints.hasBoundedWidth || !constraints.hasBoundedHeight) {
        return const SizedBox.shrink();
      }
      final (scale, height) = layout(constraints.biggest, minHeight: minHeight);
      if (scale <= 0) return const SizedBox.shrink();
      return Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: width * scale,
          height: height * scale,
          child: FittedBox(
            fit: BoxFit.fill,
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              height: height,
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.0,
                child: Builder(
                  builder: (context) => builder(context, height, scale),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
