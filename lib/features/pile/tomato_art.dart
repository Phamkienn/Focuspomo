import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../theme/tokens.dart';

/// Our own little tomato for the pile, drawn in code.
///
/// Flat and hand-drawn: a slightly lumpy body, a five-leaf calyx, two oval
/// eyes with a shine, pink cheeks and a smile. A stopped session gets a
/// yellow, worried tomato instead. The gloss is a separate layer, so a
/// rolling tomato keeps its light on the upper left.
abstract final class TomatoArt {
  /// The art spans a circle of this radius around (0, 0); the calyx pokes
  /// out a little at the top.
  static const radius = 50.0;

  /// Recorded once and reused for every tomato (scaled and turned).
  static ui.Picture picture({required bool sad}) =>
      _record((canvas) => paintTurning(canvas, sad: sad));

  /// The gloss, drawn over [picture] without turning.
  static ui.Picture glossPicture() => _record(paintGloss);

  /// A whole tomato standing upright. [blink] closes the eyes (0 to 1).
  static void paint(Canvas canvas, {required bool sad, double blink = 0}) {
    paintTurning(canvas, sad: sad, blink: blink);
    paintGloss(canvas);
  }

  /// Everything that turns when the tomato rolls.
  static void paintTurning(
    Canvas canvas, {
    required bool sad,
    double blink = 0,
  }) {
    _body(canvas, sad);
    _calyx(canvas);
    _face(canvas, sad, blink.clamp(0.0, 1.0));
  }

  static void paintGloss(Canvas canvas) {
    canvas
      ..save()
      ..translate(-24, -19)
      ..rotate(-0.7)
      ..drawOval(
        Rect.fromCenter(center: Offset.zero, width: 19, height: 8.5),
        Paint()..color = const Color(0x59FFFFFF),
      )
      ..restore();
  }

  static ui.Picture _record(void Function(Canvas canvas) draw) {
    final recorder = ui.PictureRecorder();
    draw(Canvas(recorder));
    return recorder.endRecording();
  }

  static void _body(Canvas canvas, bool sad) {
    // A circle with a little hand-drawn wobble (same wobble every time).
    const wobble = [0.0, 0.025, -0.01, 0.02, -0.02, 0.015, -0.015, 0.02, 0.0];
    final points = [
      for (var i = 0; i < wobble.length; i++)
        Offset.fromDirection(
          i / wobble.length * 2 * math.pi - math.pi / 2,
          radius * (1 + wobble[i]),
        ),
    ];
    final base = sad ? PomoTokens.tomatoSad : PomoTokens.tomato;
    canvas.drawPath(_smoothClosed(points), Paint()..color = base);
  }

  static void _calyx(Canvas canvas) {
    const center = Offset(0, -41);
    final leaf = Paint()..color = PomoTokens.leaf;
    // Five leaves in a star, a little uneven, like a quick brush stroke.
    const leaves = <(double degrees, double length)>[
      (-155, 21),
      (-28, 20),
      (165, 17),
      (18, 18),
      (88, 14),
    ];
    for (final (deg, length) in leaves) {
      canvas.drawPath(_leaf(center, deg * math.pi / 180, length, 6.5), leaf);
    }
    // Stem.
    canvas.drawPath(
      Path()
        ..moveTo(center.dx, center.dy + 2)
        ..quadraticBezierTo(-1, -50, 4, -56),
      Paint()
        ..color = PomoTokens.leafDeep
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(center, 6, Paint()..color = PomoTokens.leafDeep);
  }

  static void _face(Canvas canvas, bool sad, double blink) {
    // Eyes squash to a line as they close.
    final open = 1 - 0.85 * blink;
    const ink = PomoTokens.textFace;
    final cheek = Paint()..color = PomoTokens.blush.withValues(alpha: 0.5);
    for (final x in [-22.0, 22.0]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, 13), width: 12, height: 7),
        cheek,
      );
    }

    final inkFill = Paint()..color = ink;
    final inkLine = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;

    if (sad) {
      // Worried brows (high in the middle) over dot eyes, a little frown.
      for (final x in [-11.0, 11.0]) {
        canvas.drawOval(
          Rect.fromCenter(center: Offset(x, 3), width: 6.4, height: 6.4 * open),
          inkFill,
        );
        final out = x < 0 ? -1.0 : 1.0;
        canvas.drawLine(
          Offset(x - 3 * out, -9.5),
          Offset(x + 4 * out, -6.5),
          inkLine,
        );
      }
      canvas.drawPath(
        Path()
          ..moveTo(-6, 16)
          ..quadraticBezierTo(0, 11, 6, 16),
        inkLine,
      );
      return;
    }

    for (final x in [-11.0, 11.0]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, 2), width: 6.5, height: 9 * open),
        inkFill,
      );
      if (blink < 0.3) {
        canvas.drawCircle(
          Offset(x + 1.3, -0.4),
          1.4,
          Paint()..color = const Color(0xFFFFFFFF),
        );
      }
    }
    canvas.drawPath(
      Path()
        ..moveTo(-6, 12)
        ..quadraticBezierTo(0, 18.5, 6, 12),
      inkLine,
    );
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

  /// A smooth closed curve through [points] (Catmull-Rom as cubics).
  static Path _smoothClosed(List<Offset> points) {
    final n = points.length;
    final path = Path()..moveTo(points[0].dx, points[0].dy);
    for (var i = 0; i < n; i++) {
      final p0 = points[(i - 1 + n) % n];
      final p1 = points[i];
      final p2 = points[(i + 1) % n];
      final p3 = points[(i + 2) % n];
      final c1 = p1 + (p2 - p0) / 6;
      final c2 = p2 - (p3 - p1) / 6;
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
    }
    return path..close();
  }
}
