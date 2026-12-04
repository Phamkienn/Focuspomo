import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/formats.dart';
import '../../domain/focus_session.dart';
import '../../theme/pomo_theme.dart';
import '../../theme/tokens.dart';
import 'day_layout.dart';

/// Hours down the side, one column per day, a colored block per session.
///
/// Opens scrolled to the first session in view (or to the current hour).
/// The blocks fade in a moment after the page. A red line marks now.
class Timeline extends StatefulWidget {
  const Timeline({
    super.key,
    required this.days,
    required this.sessions,
    required this.now,
    required this.onTapSession,
    this.hourHeight = 72,
  });

  /// Local midnights, oldest first.
  final List<DateTime> days;
  final List<FocusSession> sessions;

  /// The current time (local), read again every minute.
  final DateTime Function() now;
  final ValueChanged<FocusSession> onTapSession;
  final double hourHeight;

  /// Room for the hour labels.
  static const gutter = 52.0;
  static const rightPadding = 10.0;
  static const _padTop = 14.0, _padBottom = 28.0;

  /// The smallest block, so a one-minute session can still be tapped.
  static const minBlockHeight = 22.0;

  @override
  State<Timeline> createState() => _TimelineState();
}

class _TimelineState extends State<Timeline>
    with SingleTickerProviderStateMixin {
  ScrollController? _scroll;
  Timer? _minute;

  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void initState() {
    super.initState();
    // Keep the "now" line on time.
    _minute = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduceMotion) {
      _enter.value = 1;
    } else if (_enter.isDismissed) {
      _enter.forward();
    }
  }

  @override
  void dispose() {
    _minute?.cancel();
    _scroll?.dispose();
    _enter.dispose();
    super.dispose();
  }

  double get _perMinute => widget.hourHeight / 60;

  /// Where to open: the hour of the first session in view, else two hours
  /// before now (today), else 8:00.
  double _openingOffset(DateTime now, double viewport) {
    double? firstMinute;
    for (final day in widget.days) {
      final end = addDays(day, 1);
      for (final s in widget.sessions) {
        final start = s.start.toLocal();
        if (!s.end.toLocal().isAfter(day) || !start.isBefore(end)) continue;
        final minute = math.max(0.0, start.difference(day).inMinutes * 1.0);
        firstMinute = math.min(firstMinute ?? minute, minute);
      }
    }
    final todayInView = widget.days.any((d) => isSameDay(d, now));
    // A whole hour at the top, its label clear of the faded edge.
    final hour = firstMinute != null
        ? (firstMinute / 60 - 0.25).floorToDouble()
        : todayInView
        ? (now.hour - 2).toDouble()
        : 8.0;
    final content =
        Timeline._padTop + 24 * widget.hourHeight + Timeline._padBottom;
    return (Timeline._padTop + hour * widget.hourHeight - 22).clamp(
      0.0,
      math.max(0.0, content - viewport),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final now = widget.now();
    return LayoutBuilder(
      builder: (context, box) {
        final scroll = _scroll ??= ScrollController(
          initialScrollOffset: _openingOffset(now, box.maxHeight),
        );
        final columns = widget.days.length;
        final columnWidth =
            (box.maxWidth - Timeline.gutter - Timeline.rightPadding) / columns;
        final dayHeight = 24 * widget.hourHeight;
        final minMinutes = Timeline.minBlockHeight / _perMinute;

        final blocks = <Positioned>[];
        for (var i = 0; i < columns; i++) {
          final day = widget.days[i];
          final placed = layoutDay(
            widget.sessions,
            day,
            addDays(day, 1),
            minMinutes: minMinutes,
          );
          for (final p in placed) {
            final laneWidth = columnWidth / p.lanes;
            final top = Timeline._padTop + p.top * _perMinute;
            final height = math.min(
              math.max(
                (p.bottom - p.top) * _perMinute,
                Timeline.minBlockHeight,
              ),
              Timeline._padTop + dayHeight - top,
            );
            blocks.add(
              Positioned(
                key: ValueKey('${p.session.id}@$i'),
                left: Timeline.gutter + i * columnWidth + p.lane * laneWidth,
                top: top,
                width: laneWidth,
                height: height,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(2, 1, 2, 1),
                  child: SessionBlock(
                    session: p.session,
                    onTap: () => widget.onTapSession(p.session),
                  ),
                ),
              ),
            );
          }
        }

        final nowColumn = widget.days.indexWhere((d) => isSameDay(d, now));
        return ShaderMask(
          // Soft edges where the list meets the header and the bottom.
          blendMode: BlendMode.dstIn,
          shaderCallback: (rect) => LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: const [
              Color(0x00000000),
              Color(0xFF000000),
              Color(0xFF000000),
              Color(0x00000000),
            ],
            stops: [0, 14 / rect.height, 1 - 20 / rect.height, 1],
          ).createShader(rect),
          child: SingleChildScrollView(
            controller: scroll,
            child: SizedBox(
              height: Timeline._padTop + dayHeight + Timeline._padBottom,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _GridPainter(
                        hourHeight: widget.hourHeight,
                        top: Timeline._padTop,
                        columns: columns,
                        line: c.textSecondary.withValues(alpha: 0.16),
                        label: TextStyle(
                          fontFamily: PomoTheme.fontFamily,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                  ),
                  ...[
                    for (final block in blocks)
                      _Entering(animation: _enter, child: block),
                  ],
                  if (nowColumn >= 0)
                    Positioned(
                      left: Timeline.gutter + nowColumn * columnWidth - 4,
                      width: columnWidth + 4,
                      top:
                          Timeline._padTop +
                          (now.hour * 60 + now.minute) * _perMinute -
                          4,
                      height: 8,
                      child: const IgnorePointer(child: _NowLine()),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Fades and settles a positioned block in, a beat after the page.
class _Entering extends StatelessWidget {
  const _Entering({required this.animation, required this.child});

  final Animation<double> animation;
  final Positioned child;

  @override
  Widget build(BuildContext context) {
    final block = child;
    return Positioned(
      key: block.key,
      left: block.left,
      top: block.top,
      width: block.width,
      height: block.height,
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, child) {
          final t = Curves.easeOutCubic.transform(
            ((animation.value - 0.25) / 0.75).clamp(0.0, 1.0),
          );
          return Opacity(
            opacity: t,
            child: Transform.translate(
              offset: Offset(0, 8 * (1 - t)),
              child: child,
            ),
          );
        },
        child: block.child,
      ),
    );
  }
}

class _NowLine extends StatelessWidget {
  const _NowLine();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: const BoxDecoration(
            color: PomoTokens.today,
            shape: BoxShape.circle,
          ),
        ),
        Expanded(child: Container(height: 2, color: PomoTokens.today)),
      ],
    );
  }
}

/// One session in the calendar: its task's color, name and length.
class SessionBlock extends StatelessWidget {
  const SessionBlock({super.key, required this.session, required this.onTap});

  final FocusSession session;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final s = session;
    final stopped = s.result == SessionResult.stopped;
    // A touch deeper than the tag color, so white text reads well.
    final fill = Color.lerp(Color(s.taskColor), const Color(0xFF000000), 0.1)!;
    final ink = stopped
        ? c.textPrimary
        : fill.computeLuminance() > 0.36
        ? PomoTokens.textFace
        : const Color(0xFFFFFFFF);
    final start = s.start.toLocal(), end = s.end.toLocal();
    final label =
        '${s.taskName}, ${hourMinute(start)} đến ${hourMinute(end)}, '
        '${durationLong(s.focusedSeconds)}${stopped ? ', dừng sớm' : ''}';
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: stopped ? fill.withValues(alpha: 0.24) : fill,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: stopped
              ? BorderSide(color: fill.withValues(alpha: 0.9), width: 1.5)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: LayoutBuilder(
            builder: (context, box) {
              final narrow = box.maxWidth < 64;
              final title = TextStyle(
                fontSize: narrow ? 11 : 13,
                fontWeight: FontWeight.w900,
                color: ink,
                height: 1.15,
              );
              final detail = TextStyle(
                fontSize: narrow ? 10.5 : 12,
                fontWeight: FontWeight.w800,
                color: ink.withValues(alpha: 0.72),
                height: 1.15,
              );
              final length = durationShort(s.focusedSeconds);
              final oneLine = box.maxHeight < 38;
              return Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: narrow ? 4 : 8,
                  vertical: oneLine ? 2 : 5,
                ),
                child: oneLine
                    ? Align(
                        alignment: Alignment.centerLeft,
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(text: s.taskName, style: title),
                              if (!narrow)
                                TextSpan(text: '  $length', style: detail),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                          softWrap: false,
                        ),
                      )
                    // What does not fit is cut off at the block's edge.
                    : ClipRect(
                        child: OverflowBox(
                          alignment: Alignment.topLeft,
                          maxHeight: double.infinity,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.taskName,
                                style: title,
                                maxLines: narrow ? 2 : 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                length,
                                style: detail,
                                maxLines: 1,
                                overflow: TextOverflow.clip,
                                softWrap: false,
                              ),
                            ],
                          ),
                        ),
                      ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  _GridPainter({
    required this.hourHeight,
    required this.top,
    required this.columns,
    required this.line,
    required this.label,
  });

  final double hourHeight;
  final double top;
  final int columns;
  final Color line;
  final TextStyle label;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = line
      ..strokeWidth = 1;
    final left = Timeline.gutter;
    final right = size.width - Timeline.rightPadding;
    for (var h = 0; h <= 24; h++) {
      final y = top + h * hourHeight;
      canvas.drawLine(Offset(left, y), Offset(right, y), paint);
      if (h == 24) continue;
      final text = TextPainter(
        text: TextSpan(
          text: '${h.toString().padLeft(2, '0')}:00',
          style: label,
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, Offset(left - 10 - text.width, y - text.height / 2));
      text.dispose();
    }
    // Light lines between the days.
    if (columns > 1) {
      final width = (right - left) / columns;
      for (var i = 1; i < columns; i++) {
        final x = left + i * width;
        canvas.drawLine(
          Offset(x, top),
          Offset(x, top + 24 * hourHeight),
          paint..color = line.withValues(alpha: line.a * 0.6),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) =>
      old.hourHeight != hourHeight ||
      old.top != top ||
      old.columns != columns ||
      old.line != line ||
      old.label != label;
}
