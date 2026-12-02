import 'package:flutter/material.dart';

import 'app_theme.dart';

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
                ? IconButton(
                    tooltip: _obscure ? '비밀번호 보기' : '비밀번호 숨기기',
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      color: context.jhy.muted,
                      size: 20,
                    ),
                  )
                : null,
          ),
        ),
      ],
    );
  }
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
