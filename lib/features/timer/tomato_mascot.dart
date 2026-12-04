import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../theme/tokens.dart';
import '../pile/tomato_art.dart';

/// Our tomato character standing on its own: the start screen, errors and
/// the "good job" card. The same art as the tomatoes in the pile.
///
/// Idles with a soft squash-and-stretch "breath" and blinks now and then.
/// [cheer] raises its arms among confetti. Stays still when the system asks
/// for reduced motion.
class TomatoMascot extends StatefulWidget {
  const TomatoMascot({
    super.key,
    this.size = 160,
    this.sad = false,
    this.cheer = false,
  });

  final double size;

  /// Yellow and worried (a stopped session, an error).
  final bool sad;

  /// Arms up, with confetti: a finished focus session.
  final bool cheer;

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
      label: widget.sad ? 'Cà chua buồn' : 'Cà chua',
      image: true,
      child: SizedBox.square(
        dimension: widget.size,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = _controller.value;
            return CustomPaint(
              painter: MascotPainter(
                breath: TomatoMascot.breathAt(t),
                blink: TomatoMascot.blinkAt(t),
                sad: widget.sad,
                cheer: widget.cheer,
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Paints the mascot centered in a square of side `size.shortestSide`.
class MascotPainter extends CustomPainter {
  const MascotPainter({
    required this.breath,
    required this.blink,
    required this.sad,
    required this.cheer,
  });

  final double breath;
  final double blink;
  final bool sad;
  final bool cheer;

  /// Art units across the square (the tomato is 100 wide).
  double get _span => cheer ? 210 : 124;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..scale(size.shortestSide / _span);
    if (cheer) _confetti(canvas);
    // Squash and stretch, standing on its bottom.
    canvas
      ..translate(0, 50)
      ..scale(1 + 0.03 * breath, 1 - 0.03 * breath)
      ..translate(0, -50);
    if (cheer) _arms(canvas);
    TomatoArt.paint(canvas, sad: sad, blink: blink);
    canvas.restore();
  }

  /// Little arms waving behind the body.
  void _arms(Canvas canvas) {
    final ink = Paint()
      ..color = PomoTokens.textFace
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    final hand = Paint()..color = PomoTokens.textFace;
    for (final side in [-1.0, 1.0]) {
      final wave = 0.18 * breath * side;
      final shoulder = Offset(40 * side, 12);
      final dir = Offset.fromDirection(
        (side < 0 ? math.pi + 0.75 : -0.75) + wave,
      );
      final elbow = shoulder + dir * 16;
      final tip =
          elbow + Offset.fromDirection(dir.direction - 0.35 * side) * 14;
      canvas
        ..drawPath(
          Path()
            ..moveTo(shoulder.dx, shoulder.dy)
            ..quadraticBezierTo(elbow.dx, elbow.dy, tip.dx, tip.dy),
          ink,
        )
        ..drawCircle(tip, 4.5, hand);
    }
  }

  void _confetti(Canvas canvas) {
    // (x, y, turn, palette index); index -1 is a gold sparkle.
    const pieces = <(double, double, double, int)>[
      (-82, -60, 0.5, 0),
      (-96, -6, -0.7, 2),
      (-74, 50, 0.9, 4),
      (-44, -88, -0.3, -1),
      (6, -96, 0.8, 8),
      (50, -82, -0.9, 10),
      (86, -44, 0.3, -1),
      (96, 10, -0.5, 6),
      (78, 62, 0.7, 9),
      (-90, 82, 0.2, -1),
      (-50, 92, -0.6, 1),
      (40, 94, 0.4, 2),
      (92, 88, -0.2, 0),
      (-62, -30, 1.1, 5),
      (66, -12, -1.2, 1),
    ];
    for (final (x, y, turn, color) in pieces) {
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(turn + breath * 0.25);
      if (color < 0) {
        _sparkle(canvas, 7 + 3 * breath);
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: 11, height: 5),
            const Radius.circular(2),
          ),
          Paint()..color = PomoTokens.tagPalette[color],
        );
      }
      canvas.restore();
    }
  }

  void _sparkle(Canvas canvas, double r) {
    final path = Path()..moveTo(0, -r);
    for (var i = 1; i <= 8; i++) {
      final a = -math.pi / 2 + i * math.pi / 4;
      final d = i.isEven ? r : r * 0.3;
      path.lineTo(math.cos(a) * d, math.sin(a) * d);
    }
    canvas.drawPath(path..close(), Paint()..color = PomoTokens.gold);
  }

  @override
  bool shouldRepaint(MascotPainter oldDelegate) =>
      oldDelegate.breath != breath ||
      oldDelegate.blink != blink ||
      oldDelegate.sad != sad ||
      oldDelegate.cheer != cheer;
}
