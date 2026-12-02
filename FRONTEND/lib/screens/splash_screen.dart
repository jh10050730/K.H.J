import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_theme.dart';
import 'main_shell.dart';

/// 앱을 켠 직후 로그인 상태를 확인하는 동안 보여 주는 화면.
///
/// 무료 서버는 한동안 요청이 없으면 잠들어 첫 응답에 20초~1분이 걸린다.
/// 그래서 돌아가는 건조기 그림으로 기다리는 중임을 보여 주고, 몇 초가 지나면
/// 왜 오래 걸리는지 안내한다. [error]가 있으면 다시 시도 버튼을 보여 준다.
class LoadingSplash extends StatefulWidget {
  const LoadingSplash({
    super.key,
    this.error,
    this.onRetry,
    this.onSkip,
    this.slowAfter = const Duration(seconds: 4),
  });

  /// 서버에 닿지 못했을 때의 안내(없으면 기다리는 중).
  final String? error;
  final VoidCallback? onRetry;

  /// 로그인 화면으로 넘어가기.
  final VoidCallback? onSkip;

  /// 이 시간이 지나면 '서버를 깨우는 중' 안내를 덧붙인다.
  final Duration slowAfter;

  @override
  State<LoadingSplash> createState() => _LoadingSplashState();
}

class _LoadingSplashState extends State<LoadingSplash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );
  Timer? _slowTimer;
  bool _slow = false;

  @override
  void initState() {
    super.initState();
    _slowTimer = Timer(widget.slowAfter, () {
      if (mounted) setState(() => _slow = true);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 동작 줄이기 설정이면 드럼을 멈춘 그림으로 둔다.
    if (MediaQuery.disableAnimationsOf(context)) {
      _spin.stop();
    } else if (!_spin.isAnimating && widget.error == null) {
      _spin.repeat();
    }
  }

  @override
  void didUpdateWidget(LoadingSplash oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.error != null) {
      _spin.stop();
    } else if (oldWidget.error != null) {
      _slow = false;
      _slowTimer?.cancel();
      _slowTimer = Timer(widget.slowAfter, () {
        if (mounted) setState(() => _slow = true);
      });
      if (!MediaQuery.disableAnimationsOf(context)) _spin.repeat();
    }
  }

  @override
  void dispose() {
    _slowTimer?.cancel();
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final error = widget.error;
    final palette = context.jhy;
    final String title;
    final String? detail;
    if (error != null) {
      title = '서버에 연결하지 못했어요';
      detail = error;
    } else if (_slow) {
      title = '서버를 깨우는 중이에요';
      detail = '한동안 쓰지 않으면 서버가 잠들어요.\n처음 연결은 최대 1분 정도 걸릴 수 있어요.';
    } else {
      title = '건조기 현황을 불러오는 중이에요';
      detail = null;
    }
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const JhyWordmark(fontSize: 40),
                const SizedBox(height: 36),
                Semantics(
                  label: error == null ? '불러오는 중' : '연결 실패',
                  child: SizedBox.square(
                    dimension: 148,
                    child: AnimatedBuilder(
                      animation: _spin,
                      builder: (context, _) => CustomPaint(
                        painter: _DryerPainter(
                          turn: _spin.value,
                          body: palette.raised,
                          outline: palette.border,
                          glass: palette.background,
                          accent: error == null
                              ? JhyColors.purple
                              : palette.redText,
                          clothes: const [
                            JhyColors.cyan,
                            JhyColors.green,
                            Color(0xFFFFB800),
                          ],
                          knob: palette.muted,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 32),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: Column(
                    key: ValueKey(title),
                    children: [
                      Text(
                        title,
                        key: const Key('splashTitle'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: palette.text,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (detail != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          detail,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: palette.secondaryText,
                            fontSize: 14,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (error == null) ...[
                  const SizedBox(height: 24),
                  SizedBox(
                    width: 160,
                    child: LinearProgressIndicator(
                      minHeight: 4,
                      borderRadius: BorderRadius.circular(4),
                      color: JhyColors.purple,
                      backgroundColor: palette.divider,
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 28),
                  SizedBox(
                    width: 220,
                    height: 50,
                    child: FilledButton(
                      key: const Key('splashRetry'),
                      onPressed: widget.onRetry,
                      style: FilledButton.styleFrom(
                        backgroundColor: JhyColors.purple,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text(
                        '다시 시도',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  if (widget.onSkip != null)
                    TextButton(
                      key: const Key('splashSkip'),
                      onPressed: widget.onSkip,
                      style: TextButton.styleFrom(
                        foregroundColor: palette.secondaryText,
                        minimumSize: const Size(48, 48),
                      ),
                      child: const Text('로그인 화면으로'),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 앞에서 본 건조기: 둥근 몸체, 조작부, 둥근 문 안에서 빨래가 돈다.
class _DryerPainter extends CustomPainter {
  _DryerPainter({
    required this.turn,
    required this.body,
    required this.outline,
    required this.glass,
    required this.accent,
    required this.clothes,
    required this.knob,
  });

  /// 0~1, 드럼 회전 정도.
  final double turn;
  final Color body;
  final Color outline;
  final Color glass;
  final Color accent;
  final List<Color> clothes;
  final Color knob;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final frame = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * .1, h * .04, w * .8, h * .92),
      Radius.circular(w * .12),
    );
    canvas.drawRRect(frame, Paint()..color = body);
    canvas.drawRRect(
      frame,
      Paint()
        ..color = outline
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    // 조작부: 표시등과 다이얼.
    final panelY = h * .16;
    canvas.drawCircle(
      Offset(w * .26, panelY),
      w * .035,
      Paint()..color = accent,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * .34, panelY - h * .018, w * .2, h * .036),
        const Radius.circular(4),
      ),
      Paint()..color = knob.withValues(alpha: .5),
    );
    canvas.drawCircle(Offset(w * .72, panelY), w * .055, Paint()..color = knob);
    canvas.drawLine(
      Offset(w * .14, h * .27),
      Offset(w * .86, h * .27),
      Paint()
        ..color = outline
        ..strokeWidth = 1.5,
    );

    // 문과 유리.
    final center = Offset(w * .5, h * .6);
    final doorR = w * .29;
    canvas.drawCircle(center, doorR + 6, Paint()..color = outline);
    canvas.drawCircle(center, doorR, Paint()..color = glass);

    // 돌아가는 빨래.
    canvas.save();
    canvas.clipPath(
      Path()..addOval(Rect.fromCircle(center: center, radius: doorR)),
    );
    final angle = turn * 2 * math.pi;
    for (var i = 0; i < clothes.length; i++) {
      final a = angle + i * 2 * math.pi / clothes.length;
      final p = center + Offset(math.cos(a), math.sin(a)) * doorR * .48;
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(a * 1.5);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset.zero,
            width: doorR * .62,
            height: doorR * .38,
          ),
          Radius.circular(doorR * .14),
        ),
        Paint()..color = clothes[i].withValues(alpha: .9),
      );
      canvas.restore();
    }
    // 유리 반사.
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: doorR * .78),
      math.pi * 1.1,
      math.pi * .35,
      false,
      Paint()
        ..color = Colors.white.withValues(alpha: .35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
    canvas.drawCircle(
      center,
      doorR,
      Paint()
        ..color = accent.withValues(alpha: .8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(_DryerPainter old) =>
      old.turn != turn || old.accent != accent || old.body != body;
}
