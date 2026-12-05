import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind, lerpDouble;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/pomo_theme.dart';
import '../../theme/tokens.dart';

/// A ruler to pick the focus length: a tick per minute, a longer tick and a
/// number every five minutes. Drag or fling it; it settles on a whole
/// minute, with a light tick at each one. The minute under the red line in
/// the middle is the value; numbers shrink and fade away from it.
class DurationRuler extends StatefulWidget {
  const DurationRuler({
    super.key,
    required this.minutes,
    required this.onChanged,
    required this.min,
    required this.max,
    this.haptics = true,
  });

  final int minutes;
  final ValueChanged<int> onChanged;
  final int min;
  final int max;
  final bool haptics;

  /// Pixels per minute.
  static const spacing = 14.0;
  static const height = 92.0;

  @override
  State<DurationRuler> createState() => _DurationRulerState();
}

class _DurationRulerState extends State<DurationRuler> {
  late final ScrollController _scroll = ScrollController(
    initialScrollOffset: _offsetOf(widget.minutes),
  )..addListener(_onScroll);

  late int _value = widget.minutes.clamp(widget.min, widget.max);

  double _offsetOf(int minutes) =>
      (minutes.clamp(widget.min, widget.max) - widget.min) *
      DurationRuler.spacing;

  void _onScroll() {
    final minutes = (widget.min + (_scroll.offset / DurationRuler.spacing))
        .round()
        .clamp(widget.min, widget.max);
    if (minutes == _value) return;
    setState(() => _value = minutes);
    if (widget.haptics) unawaited(HapticFeedback.selectionClick());
    widget.onChanged(minutes);
  }

  void _step(int minutes) {
    if (!_scroll.hasClients) return;
    unawaited(
      _scroll.animateTo(
        _offsetOf(_value + minutes),
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return Semantics(
      slider: true,
      label: 'Thời gian tập trung',
      value: '$_value phút',
      increasedValue: '${math.min(widget.max, _value + 1)} phút',
      decreasedValue: '${math.max(widget.min, _value - 1)} phút',
      onIncrease: () => _step(1),
      onDecrease: () => _step(-1),
      child: SizedBox(
        height: DurationRuler.height,
        child: LayoutBuilder(
          builder: (context, box) {
            final width = box.maxWidth;
            return ShaderMask(
              // The ends fade out.
              blendMode: BlendMode.dstIn,
              shaderCallback: (rect) => const LinearGradient(
                colors: [
                  Color(0x00000000),
                  Color(0xFF000000),
                  Color(0xFF000000),
                  Color(0x00000000),
                ],
                stops: [0, 0.18, 0.82, 1],
              ).createShader(rect),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _RulerPainter(
                        scroll: _scroll,
                        min: widget.min,
                        max: widget.max,
                        value: _value,
                        ink: c.textPrimary,
                        faint: c.textSecondary,
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: ScrollConfiguration(
                      // Windows: drag with the mouse too.
                      behavior: ScrollConfiguration.of(context).copyWith(
                        dragDevices: PointerDeviceKind.values.toSet(),
                        scrollbars: false,
                        overscroll: false,
                      ),
                      child: SingleChildScrollView(
                        controller: _scroll,
                        scrollDirection: Axis.horizontal,
                        physics: const _WholeMinutes(),
                        child: SizedBox(
                          width:
                              (widget.max - widget.min) *
                                  DurationRuler.spacing +
                              width,
                          height: DurationRuler.height,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Lands every drag and fling on a whole minute.
class _WholeMinutes extends ScrollPhysics {
  const _WholeMinutes({super.parent});

  @override
  _WholeMinutes applyTo(ScrollPhysics? ancestor) =>
      _WholeMinutes(parent: buildParent(ancestor));

  @override
  ScrollPhysics? buildParent(ScrollPhysics? ancestor) =>
      const BouncingScrollPhysics(decelerationRate: ScrollDecelerationRate.fast)
          .applyTo(ancestor);

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if ((velocity <= 0 && position.pixels <= position.minScrollExtent) ||
        (velocity >= 0 && position.pixels >= position.maxScrollExtent)) {
      return super.createBallisticSimulation(position, velocity);
    }
    final glide = super.createBallisticSimulation(position, velocity);
    final end = glide?.x(double.infinity) ?? position.pixels;
    final target =
        ((end / DurationRuler.spacing).round() * DurationRuler.spacing)
            .clamp(position.minScrollExtent, position.maxScrollExtent)
            .toDouble();
    final tolerance = toleranceFor(position);
    if ((target - position.pixels).abs() < tolerance.distance &&
        velocity.abs() < tolerance.velocity) {
      return null;
    }
    return ScrollSpringSimulation(
      spring,
      position.pixels,
      target,
      velocity,
      tolerance: tolerance,
    );
  }
}

class _RulerPainter extends CustomPainter {
  _RulerPainter({
    required this.scroll,
    required this.min,
    required this.max,
    required this.value,
    required this.ink,
    required this.faint,
  }) : super(repaint: scroll);

  final ScrollController scroll;
  final int min;
  final int max;
  final int value;
  final Color ink;
  final Color faint;

  static const _tickBottom = 74.0;
  static const _labelCenter = 26.0;

  @override
  void paint(Canvas canvas, Size size) {
    const spacing = DurationRuler.spacing;
    final center = size.width / 2;
    final offset = scroll.hasClients
        ? scroll.offset
        : (value - min) * spacing.toDouble();
    final at = offset / spacing; // minutes past [min] under the line

    final first = math.max(min, (min + at - center / spacing).floor() - 1);
    final last = math.min(max, (min + at + center / spacing).ceil() + 1);
    final tick = Paint()
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (var m = first; m <= last; m++) {
      final x = center + (m - min - at) * spacing;
      // 0 under the line, 1 at the edges.
      final away = ((x - center).abs() / center).clamp(0.0, 1.0);
      final five = m % 5 == 0;
      tick.color = faint.withValues(alpha: lerpDouble(0.95, 0.3, away)!);
      canvas.drawLine(
        Offset(x, _tickBottom - (five ? 28 : 14)),
        Offset(x, _tickBottom),
        tick,
      );
      if (!five) continue;
      // Bigger and darker towards the middle.
      final near = 1 - Curves.easeOut.transform((away * 1.8).clamp(0.0, 1.0));
      final chosen = m == value;
      _label(
        canvas,
        '$m',
        Offset(x, _labelCenter),
        size: lerpDouble(14, 26, near)!,
        color: chosen
            ? ink
            : faint.withValues(alpha: lerpDouble(0.45, 1, near)!),
        weight: chosen || near > 0.6 ? FontWeight.w900 : FontWeight.w700,
      );
    }

    // The line in the middle, with a small pointer under it.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(center, _tickBottom - 15),
          width: 4,
          height: 38,
        ),
        const Radius.circular(2),
      ),
      Paint()..color = PomoTokens.today,
    );
    canvas.drawPath(
      Path()
        ..moveTo(center, _tickBottom + 7)
        ..lineTo(center - 6, _tickBottom + 15)
        ..lineTo(center + 6, _tickBottom + 15)
        ..close(),
      Paint()..color = PomoTokens.today,
    );
  }

  void _label(
    Canvas canvas,
    String text,
    Offset at, {
    required double size,
    required Color color,
    required FontWeight weight,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: PomoTheme.fontFamily,
          fontSize: size,
          fontWeight: weight,
          color: color,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter
      ..paint(canvas, at - Offset(painter.width / 2, painter.height / 2))
      ..dispose();
  }

  @override
  bool shouldRepaint(_RulerPainter old) =>
      old.scroll != scroll ||
      old.value != value ||
      old.min != min ||
      old.max != max ||
      old.ink != ink ||
      old.faint != faint;
}
