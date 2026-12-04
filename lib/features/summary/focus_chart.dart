import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/formats.dart';
import '../../theme/pomo_theme.dart';
import 'summary_stats.dart';

/// Focus time per day: one column per day, one hue.
///
/// The selected day is the deep accent with its value on top; the other days
/// are a lighter step of the same hue. Grid lines carry the scale and a
/// neutral line marks the daily average. Tap a column to select its day.
/// Columns grow from the baseline when the period changes.
class FocusChart extends StatefulWidget {
  const FocusChart({
    super.key,
    required this.days,
    required this.seconds,
    required this.today,
    required this.selected,
    required this.onSelect,
    this.average,
  });

  final List<DateTime> days;

  /// Focus seconds of each of [days].
  final List<int> seconds;
  final DateTime today;
  final DateTime? selected;
  final ValueChanged<DateTime> onSelect;

  /// Seconds per day, drawn as a line when set.
  final int? average;

  static const height = 196.0;

  @override
  State<FocusChart> createState() => _FocusChartState();
}

class _FocusChartState extends State<FocusChart>
    with SingleTickerProviderStateMixin {
  late final AnimationController _grow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _start();
  }

  @override
  void didUpdateWidget(FocusChart old) {
    super.didUpdateWidget(old);
    if (old.days.first != widget.days.first ||
        old.days.length != widget.days.length) {
      _grow.value = 0;
      _start();
    }
  }

  void _start() {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduceMotion) {
      _grow.value = 1;
    } else if (!_grow.isAnimating && _grow.value < 1) {
      _grow.forward();
    }
  }

  @override
  void dispose() {
    _grow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final days = widget.days;
    final description = StringBuffer('Thời gian tập trung theo ngày. ');
    for (var i = 0; i < days.length; i++) {
      if (days[i].isAfter(widget.today)) break;
      description.write(
        '${weekdayShort(days[i])} ${dayMonth(days[i])}: '
        '${durationLong(widget.seconds[i])}. ',
      );
    }
    return Semantics(
      label: description.toString(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (details) {
          final box = context.findRenderObject()! as RenderBox;
          final i = _ChartPainter.indexAt(
            details.localPosition.dx,
            box.size.width,
            days.length,
          );
          if (i != null && !days[i].isAfter(widget.today)) {
            widget.onSelect(days[i]);
          }
        },
        child: SizedBox(
          height: FocusChart.height,
          width: double.infinity,
          child: AnimatedBuilder(
            animation: _grow,
            builder: (context, _) => CustomPaint(
              painter: _ChartPainter(
                days: days,
                seconds: widget.seconds,
                today: widget.today,
                selected: widget.selected,
                average: widget.average,
                grow: _grow.value,
                accent: dark
                    ? const Color(0xFFFF9A55)
                    : const Color(0xFFE0652A),
                rest: dark ? const Color(0xFF8C5A3E) : const Color(0xFFF6BE98),
                grid: c.textSecondary.withValues(alpha: 0.18),
                ink: c.textPrimary,
                faint: c.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.days,
    required this.seconds,
    required this.today,
    required this.selected,
    required this.average,
    required this.grow,
    required this.accent,
    required this.rest,
    required this.grid,
    required this.ink,
    required this.faint,
  });

  final List<DateTime> days;
  final List<int> seconds;
  final DateTime today;
  final DateTime? selected;
  final int? average;
  final double grow;
  final Color accent, rest, grid, ink, faint;

  static const _left = 34.0, _right = 4.0, _top = 24.0, _bottom = 26.0;

  /// The column under x, if any.
  static int? indexAt(double x, double width, int count) {
    final slot = (width - _left - _right) / count;
    final i = ((x - _left) / slot).floor();
    return i < 0 || i >= count ? null : i;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final plotW = size.width - _left - _right;
    final baseline = size.height - _bottom;
    final plotH = baseline - _top;
    final most = seconds.fold(0, math.max);
    final step = gridStepMinutes(math.max(most, average ?? 0)) * 60;
    final top =
        math.max(1, (math.max(most, average ?? 0) / step).ceil()) * step;
    double y(num s) => baseline - s / top * plotH;

    // Grid: hairlines with their values on the left.
    final line = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var s = 0; s <= top; s += step) {
      canvas.drawLine(
        Offset(_left, y(s)),
        Offset(size.width - _right, y(s)),
        line,
      );
      if (s > 0) {
        _text(
          canvas,
          durationShort(s),
          Offset(_left - 6, y(s)),
          faint,
          11,
          align: _Align.rightMiddle,
        );
      }
    }

    final slot = plotW / days.length;
    final bar = math.min(24.0, slot * 0.62);
    final dense = days.length > 10;
    for (var i = 0; i < days.length; i++) {
      final day = days[i];
      final cx = _left + slot * (i + 0.5);
      final isSelected = selected != null && isSameDay(day, selected!);
      final isToday = isSameDay(day, today);

      // Columns rise one after another.
      final delay = i / days.length * 0.35;
      final t = Curves.easeOutCubic.transform(
        ((grow - delay) / (1 - delay)).clamp(0.0, 1.0),
      );
      if (day.isAfter(today)) {
        canvas.drawCircle(
          Offset(cx, baseline - 3),
          math.min(3, bar / 2),
          Paint()..color = grid,
        );
      } else if (seconds[i] > 0) {
        final h = math.max(2.0, (baseline - y(seconds[i])) * t);
        final r = Radius.circular(math.min(4, bar / 2));
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTRB(cx - bar / 2, baseline - h, cx + bar / 2, baseline),
            topLeft: r,
            topRight: r,
          ),
          Paint()..color = isSelected ? accent : rest,
        );
        if (isSelected && t > 0.6) {
          _text(
            canvas,
            durationShort(seconds[i]),
            Offset(cx, baseline - h - 4),
            ink,
            12.5,
            weight: FontWeight.w900,
            align: _Align.centerBottom,
          );
        }
      }

      // Day labels: all of a week; the 1st, every 5th and the chosen day
      // of a month.
      final nearSelected =
          selected != null &&
          (day.difference(selected!).inHours / 24).abs() < 2.5;
      final show =
          !dense ||
          isSelected ||
          ((day.day == 1 || day.day % 5 == 0) && !nearSelected);
      if (show) {
        _text(
          canvas,
          dense ? '${day.day}' : weekdayShort(day),
          Offset(cx, baseline + 7),
          isSelected || isToday ? ink : faint,
          11.5,
          weight: isSelected || isToday ? FontWeight.w900 : FontWeight.w700,
          align: _Align.centerTop,
        );
      }
    }

    // The daily average: a neutral line, labeled at its right end.
    final avg = average;
    if (avg != null && avg > 0) {
      final ay = y(avg);
      canvas.drawLine(
        Offset(_left, ay),
        Offset(size.width - _right, ay),
        Paint()
          ..color = faint.withValues(alpha: 0.7)
          ..strokeWidth = 1.5,
      );
      _text(
        canvas,
        'TB ${durationShort(avg)}',
        Offset(size.width - _right, ay - 3),
        faint,
        11,
        weight: FontWeight.w800,
        align: _Align.rightBottom,
      );
    }
  }

  void _text(
    Canvas canvas,
    String text,
    Offset at,
    Color color,
    double size, {
    FontWeight weight = FontWeight.w700,
    required _Align align,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: PomoTheme.fontFamily,
          fontSize: size,
          fontWeight: weight,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final offset = switch (align) {
      _Align.rightMiddle => at - Offset(painter.width, painter.height / 2),
      _Align.centerBottom => at - Offset(painter.width / 2, painter.height),
      _Align.centerTop => at - Offset(painter.width / 2, 0),
      _Align.rightBottom => at - Offset(painter.width, painter.height),
    };
    painter
      ..paint(canvas, offset)
      ..dispose();
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.grow != grow ||
      old.selected != selected ||
      old.seconds != seconds ||
      old.days != days ||
      old.average != average ||
      old.accent != accent ||
      old.ink != ink;
}

enum _Align { rightMiddle, centerBottom, centerTop, rightBottom }
