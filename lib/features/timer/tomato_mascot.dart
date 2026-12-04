import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../theme/tokens.dart';

/// Our own tomato character, drawn in code (no image assets).
///
/// Idles with a soft squash-and-stretch "breath" and blinks now and then.
/// Stays still when the system asks for reduced motion.
class TomatoMascot extends StatefulWidget {
  const TomatoMascot({super.key, this.size = 160, this.sad = false});

  final double size;

  /// Yellow, used for abandoned sessions (Phase 1).
  final bool sad;

  @override
  State<TomatoMascot> createState() => _TomatoMascotState();

  /// 0..1, two smooth breaths per loop.
  static double breathAt(double t) => (1 - math.cos(t * 4 * math.pi)) / 2;

  /// 0 = open, 1 = closed. A quick blink at 88–93% of the loop.
  static double blinkAt(double t) {
    const start = 0.88, end = 0.93;
    if (t < start || t > end) return 0;
    final p = (t - start) / (end - start); // 0..1
    return 1 - (2 * p - 1).abs(); // triangle 0 → 1 → 0
  }
}

class _TomatoMascotState extends State<TomatoMascot>
    with SingleTickerProviderStateMixin {
  // One loop = two breaths + one blink near the end.
  static const _loop = Duration(milliseconds: 5200);

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _loop,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduceMotion) {
      _controller
        ..stop()
        ..value = 0;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Cà chua',
      image: true,
      child: SizedBox.square(
        dimension: widget.size,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = _controller.value;
            return CustomPaint(
              painter: TomatoPainter(
                breath: TomatoMascot.breathAt(t),
                blink: TomatoMascot.blinkAt(t),
                sad: widget.sad,
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Paints the tomato inside a square of side `size.shortestSide`.
class TomatoPainter extends CustomPainter {
  const TomatoPainter({
    this.breath = 0,
    this.blink = 0,
    this.sad = false,
    this.showFace = true,
  });

  final double breath;
  final double blink;
  final bool sad;
  final bool showFace;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    canvas.save();
    canvas.translate((size.width - s) / 2, (size.height - s) / 2);

    _drawGroundShadow(canvas, s);

    // Squash and stretch, anchored at the bottom of the body.
    final anchor = Offset(s * 0.5, s * 0.9);
    canvas
      ..translate(anchor.dx, anchor.dy)
      ..scale(1 - 0.02 * breath, 1 + 0.035 * breath)
      ..translate(-anchor.dx, -anchor.dy);

    _drawBody(canvas, s);
    _drawCalyx(canvas, s);
    if (showFace) _drawFace(canvas, s);

    canvas.restore();
  }

  void _drawGroundShadow(Canvas canvas, double s) {
    final paint = Paint()
      ..color = const Color(0x225E534A)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.018);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(s * 0.5, s * 0.915),
        width: s * (0.66 - 0.04 * breath),
        height: s * 0.07,
      ),
      paint,
    );
  }

  static Path bodyPath(double s) {
    Offset p(double x, double y) => Offset(x * s, y * s);
    final a = p(0.50, 0.31);
    return Path()
      ..moveTo(a.dx, a.dy)
      ..cubicTo(0.61 * s, 0.245 * s, 0.75 * s, 0.24 * s, 0.85 * s, 0.32 * s)
      ..cubicTo(0.95 * s, 0.40 * s, 0.975 * s, 0.56 * s, 0.925 * s, 0.68 * s)
      ..cubicTo(0.855 * s, 0.845 * s, 0.68 * s, 0.905 * s, 0.50 * s, 0.905 * s)
      ..cubicTo(0.32 * s, 0.905 * s, 0.145 * s, 0.845 * s, 0.075 * s, 0.68 * s)
      ..cubicTo(0.025 * s, 0.56 * s, 0.05 * s, 0.40 * s, 0.15 * s, 0.32 * s)
      ..cubicTo(0.25 * s, 0.24 * s, 0.39 * s, 0.245 * s, a.dx, a.dy)
      ..close();
  }

  void _drawBody(Canvas canvas, double s) {
    final body = bodyPath(s);
    final bounds = body.getBounds();
    final base = sad ? PomoTokens.tomatoSad : PomoTokens.tomato;
    final light = sad ? const Color(0xFFFFE28A) : PomoTokens.tomatoLight;
    final deep = sad ? const Color(0xFFF2B82E) : PomoTokens.tomatoDeep;
    canvas.drawPath(
      body,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.4),
          radius: 0.95,
          colors: [light, base, deep],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(bounds),
    );

    // Two soft ribs so it reads as a tomato, not a ball.
    final rib = Paint()
      ..color = deep.withValues(alpha: 0.28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.012
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      Path()
        ..moveTo(s * 0.33, s * 0.33)
        ..quadraticBezierTo(s * 0.25, s * 0.42, s * 0.24, s * 0.50),
      rib,
    );
    canvas.drawPath(
      Path()
        ..moveTo(s * 0.67, s * 0.33)
        ..quadraticBezierTo(s * 0.75, s * 0.42, s * 0.76, s * 0.50),
      rib,
    );

    // Shine.
    canvas.save();
    canvas.translate(s * 0.27, s * 0.43);
    canvas.rotate(-0.75);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: s * 0.12, height: s * 0.055),
      Paint()..color = const Color(0x99FFFFFF),
    );
    canvas.restore();
  }

  void _drawCalyx(Canvas canvas, double s) {
    final center = Offset(s * 0.5, s * 0.295);
    final leafPaint = Paint()..color = PomoTokens.leaf;
    const leaves = <(double angle, double length, double width)>[
      (-0.18, 0.20, 0.055),
      (0.42, 0.15, 0.045),
      (math.pi + 0.18, 0.20, 0.055),
      (math.pi - 0.42, 0.15, 0.045),
    ];
    for (final (angle, length, width) in leaves) {
      canvas.drawPath(_leaf(center, angle, length * s, width * s), leafPaint);
    }

    // Stem.
    canvas.drawPath(
      Path()
        ..moveTo(center.dx, center.dy)
        ..quadraticBezierTo(s * 0.50, s * 0.21, s * 0.555, s * 0.175),
      Paint()
        ..color = PomoTokens.leafDeep
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.038
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(center, s * 0.032, Paint()..color = PomoTokens.leafDeep);
  }

  static Path _leaf(Offset base, double angle, double length, double width) {
    final dir = Offset(math.cos(angle), math.sin(angle));
    final normal = Offset(-dir.dy, dir.dx);
    final tip = base + dir * length;
    final mid = base + dir * (length * 0.45);
    final c1 = mid + normal * width;
    final c2 = mid - normal * width;
    return Path()
      ..moveTo(base.dx, base.dy)
      ..quadraticBezierTo(c1.dx, c1.dy, tip.dx, tip.dy)
      ..quadraticBezierTo(c2.dx, c2.dy, base.dx, base.dy)
      ..close();
  }

  void _drawFace(Canvas canvas, double s) {
    const ink = PomoTokens.textFace;

    // Cheeks.
    final blush = Paint()..color = PomoTokens.blush.withValues(alpha: 0.55);
    for (final x in [0.295, 0.705]) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(s * x, s * 0.655),
          width: s * 0.09,
          height: s * 0.05,
        ),
        blush,
      );
    }

    // Eyes.
    final eyeHeight = s * 0.074 * (1 - 0.85 * blink);
    for (final x in [0.385, 0.615]) {
      final c = Offset(s * x, s * 0.58);
      canvas.drawOval(
        Rect.fromCenter(center: c, width: s * 0.052, height: eyeHeight),
        Paint()..color = ink,
      );
      if (blink < 0.4) {
        canvas.drawCircle(
          c + Offset(s * 0.009, -s * 0.016),
          s * 0.011,
          Paint()..color = const Color(0xFFFFFFFF),
        );
      }
    }

    // Mouth: a small smile (a small frown when sad).
    final smile = sad ? -1.0 : 1.0;
    canvas.drawPath(
      Path()
        ..moveTo(s * 0.465, s * 0.645)
        ..quadraticBezierTo(
          s * 0.5,
          s * (0.645 + 0.035 * smile),
          s * 0.535,
          s * 0.645,
        ),
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.017
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(TomatoPainter old) =>
      old.breath != breath ||
      old.blink != blink ||
      old.sad != sad ||
      old.showFace != showFace;
}
