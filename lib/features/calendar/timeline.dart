import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ClipOp;

import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/formats.dart';
import '../../domain/focus_session.dart';
import '../../theme/pomo_theme.dart';
import '../../theme/tokens.dart';
import '../notion/day_plan.dart';
import 'day_layout.dart';

/// Hours down the side, one column per day, a colored block per session.
///
/// Opens scrolled to the first session in view (or to the current hour).
/// The blocks fade in a moment after the page. A red line marks now.
/// Blocks of the Notion plan not studied yet are dashed outlines behind
/// the sessions ([plans]).
class Timeline extends StatefulWidget {
  const Timeline({
    super.key,
    required this.days,
    required this.sessions,
    required this.now,
    required this.onTapGroup,
    this.plans = const [],
    this.onTapPlan,
    this.hourHeight = 72,
    this.dayStartHour = 0,
  });

  /// Local midnights, oldest first.
  final List<DateTime> days;

  /// Each column runs from this hour to the same hour the next day.
  final int dayStartHour;
  final List<FocusSession> sessions;

  /// The current time (local), read again every minute.
  final DateTime Function() now;

  /// A block was tapped: one session, or a run of them.
  final ValueChanged<SessionGroup> onTapGroup;

  /// Planned blocks (from Notion) still to study.
  final List<PlanSlot> plans;
  final ValueChanged<PlanSlot>? onTapPlan;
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

  /// When the column of [day] begins and ends.
  DateTime _begins(DateTime day) => dayBegins(day, widget.dayStartHour);
  DateTime _ends(DateTime day) =>
      dayBegins(addDays(day, 1), widget.dayStartHour);

  /// Each session of [p] as a slice of its block in the column starting at
  /// [begins].
  static List<BlockSegment> _segments(PlacedGroup p, DateTime begins) {
    final span = p.bottom - p.top;
    double at(DateTime t) => span <= 0
        ? 0
        : ((t.toLocal().difference(begins).inSeconds / 60 - p.top) / span)
              .clamp(0.0, 1.0);
    return [
      for (final s in p.group.sessions)
        (
          from: span <= 0 ? 0.0 : at(s.start),
          to: span <= 0 ? 1.0 : at(s.end),
          stopped: s.result == SessionResult.stopped,
        ),
    ];
  }

  /// Where to open: the hour of the first session in view, else two hours
  /// before now (today), else 8:00.
  double _openingOffset(DateTime now, double viewport) {
    double? firstMinute;
    for (final day in widget.days) {
      final begins = _begins(day), end = _ends(day);
      for (final s in widget.sessions) {
        final start = s.start.toLocal();
        if (!s.end.toLocal().isAfter(begins) || !start.isBefore(end)) continue;
        final minute = math.max(0.0, start.difference(begins).inMinutes * 1.0);
        firstMinute = math.min(firstMinute ?? minute, minute);
      }
    }
    if (firstMinute == null) {
      for (final p in widget.plans) {
        final minute = math.max(
          0.0,
          p.start.difference(_begins(p.day)).inMinutes * 1.0,
        );
        firstMinute = math.min(firstMinute ?? minute, minute);
      }
    }
    final today = logicalDay(now, widget.dayStartHour);
    final todayInView = widget.days.any((d) => isSameDay(d, today));
    // A whole hour at the top, its label clear of the faded edge.
    final hour = firstMinute != null
        ? (firstMinute / 60 - 0.25).floorToDouble()
        : todayInView
        ? (now.difference(_begins(today)).inMinutes / 60 - 2).floorToDouble()
        : (8.0 - widget.dayStartHour);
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
        for (final (n, p) in widget.plans.indexed) {
          final i = widget.days.indexWhere((d) => isSameDay(d, p.day));
          if (i < 0) continue;
          final from = p.start.difference(_begins(p.day)).inMinutes;
          if (from < 0 || from >= 24 * 60) continue;
          final top = Timeline._padTop + from * _perMinute;
          final height = math.min(
            math.max(
              p.end.difference(p.start).inMinutes * _perMinute,
              Timeline.minBlockHeight,
            ),
            Timeline._padTop + dayHeight - top,
          );
          final onTap = widget.onTapPlan;
          blocks.add(
            Positioned(
              key: ValueKey('plan ${p.pageId} $n@$i'),
              left: Timeline.gutter + i * columnWidth,
              top: top,
              width: columnWidth,
              height: height,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(2, 1, 2, 1),
                child: PlanBlock(
                  slot: p,
                  onTap: onTap == null ? null : () => onTap(p),
                ),
              ),
            ),
          );
        }

        final groups = groupSessions(widget.sessions);
        for (var i = 0; i < columns; i++) {
          final begins = _begins(widget.days[i]);
          final placed = layoutDay(
            groups,
            begins,
            _ends(widget.days[i]),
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
                key: ValueKey('${p.group.id}@$i'),
                left: Timeline.gutter + i * columnWidth + p.lane * laneWidth,
                top: top,
                width: laneWidth,
                height: height,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(2, 1, 2, 1),
                  child: SessionBlock(
                    group: p.group,
                    segments: _segments(p, begins),
                    onTap: () => widget.onTapGroup(p.group),
                  ),
                ),
              ),
            );
          }
        }

        final today = logicalDay(now, widget.dayStartHour);
        final nowColumn = widget.days.indexWhere((d) => isSameDay(d, today));
        final nowMinutes = nowColumn < 0
            ? 0
            : now.difference(_begins(today)).inMinutes;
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
                        firstHour: widget.dayStartHour,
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
                      top: Timeline._padTop + nowMinutes * _perMinute - 4,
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

/// Where one session sits in its block, as fractions of the block's height.
typedef BlockSegment = ({double from, double to, bool stopped});

/// A session, or a run of one task's sessions, in the calendar: one block
/// in the task's color with its name, focus time and how many sessions.
///
/// In a run, the sessions are solid and the breaks between them a lighter
/// shade of the same color. A session stopped early is pale with an outline.
class SessionBlock extends StatelessWidget {
  const SessionBlock({
    super.key,
    required this.group,
    required this.segments,
    required this.onTap,
  });

  final SessionGroup group;
  final List<BlockSegment> segments;
  final VoidCallback onTap;

  static String semanticsLabel(SessionGroup g) {
    final range =
        '${hourMinute(g.start.toLocal())} đến ${hourMinute(g.end.toLocal())}';
    final pauses = g.sessions.fold(0, (n, s) => n + s.pauses);
    final paused = pauses > 0 ? ', tạm dừng $pauses lần' : '';
    if (g.isSingle) {
      final s = g.first;
      return '${s.taskName}, $range, ${durationLong(s.focusedSeconds)}'
          '${s.result == SessionResult.stopped ? ', dừng sớm' : ''}$paused';
    }
    return '${g.taskName}, $range, ${g.sessions.length} phiên, '
        'tập trung ${durationLong(g.focusedSeconds)}'
        '${g.stopped > 0 ? ', ${g.stopped} phiên dừng sớm' : ''}$paused';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final g = group;
    // A touch deeper than the tag color, so white text reads well.
    final fill = Color.lerp(Color(g.taskColor), const Color(0xFF000000), 0.1)!;
    final paleTop = segments.isEmpty || segments.first.stopped;
    final ink = paleTop
        ? c.textPrimary
        : fill.computeLuminance() > 0.36
        ? PomoTokens.textFace
        : const Color(0xFFFFFFFF);
    return Semantics(
      button: true,
      label: semanticsLabel(g),
      excludeSemantics: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(
              painter: _BlockPainter(
                segments: segments,
                fill: fill,
                run: !g.isSingle,
              ),
            ),
            Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onTap,
                child: LayoutBuilder(
                  builder: (context, box) => _label(box, ink),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _label(BoxConstraints box, Color ink) {
    final g = group;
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
    final length = durationShort(g.focusedSeconds);
    final count = g.isSingle ? null : '${g.sessions.length} phiên';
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
                    TextSpan(text: g.taskName, style: title),
                    if (!narrow) TextSpan(text: '  $length', style: detail),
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
                      g.taskName,
                      style: title,
                      maxLines: narrow ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    for (final line in [
                      if (narrow || count == null) length,
                      if (narrow && count != null) count,
                      if (!narrow && count != null) '$length · $count',
                    ])
                      Text(
                        line,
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
  }
}

/// A block of the Notion plan not studied yet: a dashed outline in its
/// tag's color, "dự kiến" when only estimated from now.
class PlanBlock extends StatelessWidget {
  const PlanBlock({super.key, required this.slot, this.onTap});

  final PlanSlot slot;
  final VoidCallback? onTap;

  static String semanticsLabel(PlanSlot p) =>
      '${p.fixed ? 'Kế hoạch' : 'Dự kiến'}: ${p.label}, '
      '${hourMinute(p.start)} đến ${hourMinute(p.end)}, ${p.detail}';

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final color = slot.color == null ? c.textSecondary : Color(slot.color!);
    final title = TextStyle(
      fontSize: 12.5,
      fontWeight: FontWeight.w900,
      color: c.textPrimary.withValues(alpha: 0.85),
      height: 1.15,
    );
    final detail = TextStyle(
      fontSize: 11.5,
      fontWeight: FontWeight.w700,
      color: c.textSecondary,
      height: 1.15,
    );
    final when = slot.fixed ? hourMinute(slot.start) : 'dự kiến';
    return Semantics(
      button: onTap != null,
      label: semanticsLabel(slot),
      excludeSemantics: true,
      child: CustomPaint(
        painter: _DashedPainter(color: color),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: LayoutBuilder(
              builder: (context, box) {
                final narrow = box.maxWidth < 64;
                final oneLine = box.maxHeight < 38;
                return Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: narrow ? 4 : 8,
                    vertical: oneLine ? 2 : 5,
                  ),
                  child: ClipRect(
                    child: OverflowBox(
                      alignment: oneLine
                          ? Alignment.centerLeft
                          : Alignment.topLeft,
                      maxHeight: double.infinity,
                      child: oneLine
                          ? Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(text: slot.label, style: title),
                                  if (!narrow)
                                    TextSpan(
                                      text: '  $when · ${slot.detail}',
                                      style: detail,
                                    ),
                                ],
                              ),
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.clip,
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  slot.label,
                                  style: title,
                                  maxLines: narrow ? 2 : 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  narrow
                                      ? slot.detail
                                      : '$when · ${slot.detail}',
                                  style: detail,
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.clip,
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
      ),
    );
  }
}

class _DashedPainter extends CustomPainter {
  _DashedPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(0.75),
      const Radius.circular(10),
    );
    canvas.drawRRect(rrect, Paint()..color = color.withValues(alpha: 0.10));
    final outline = Path()..addRRect(rrect);
    final dashes = Path();
    for (final metric in outline.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 9) {
        dashes.addPath(
          metric.extractPath(d, math.min(d + 5, metric.length)),
          Offset.zero,
        );
      }
    }
    canvas.drawPath(
      dashes,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = color.withValues(alpha: 0.8),
    );
  }

  @override
  bool shouldRepaint(_DashedPainter old) => old.color != color;
}

class _BlockPainter extends CustomPainter {
  _BlockPainter({
    required this.segments,
    required this.fill,
    required this.run,
  });

  final List<BlockSegment> segments;
  final Color fill;

  /// Several sessions: the breaks between them are tinted too.
  final bool run;

  @override
  void paint(Canvas canvas, Size size) {
    Rect slice(BlockSegment s) =>
        Rect.fromLTRB(0, s.from * size.height, size.width, s.to * size.height);
    if (run) {
      // The breaks: everything the sessions leave free.
      canvas.save();
      for (final s in segments) {
        canvas.clipRect(slice(s), clipOp: ClipOp.difference);
      }
      canvas
        ..drawRect(
          Offset.zero & size,
          Paint()..color = fill.withValues(alpha: 0.42),
        )
        ..restore();
    }
    for (final s in segments) {
      final rect = slice(s);
      if (!s.stopped) {
        canvas.drawRect(rect, Paint()..color = fill);
        continue;
      }
      // Stopped early: pale, with an outline.
      canvas
        ..drawRect(rect, Paint()..color = fill.withValues(alpha: 0.24))
        ..drawRRect(
          RRect.fromRectAndRadius(rect.deflate(0.75), const Radius.circular(9)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = fill.withValues(alpha: 0.9),
        );
    }
  }

  @override
  bool shouldRepaint(_BlockPainter old) =>
      old.fill != fill || old.run != run || old.segments != segments;
}

class _GridPainter extends CustomPainter {
  _GridPainter({
    required this.hourHeight,
    required this.firstHour,
    required this.top,
    required this.columns,
    required this.line,
    required this.label,
  });

  final double hourHeight;

  /// The hour at the top: the day starts then.
  final int firstHour;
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
          text: '${((firstHour + h) % 24).toString().padLeft(2, '0')}:00',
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
      old.firstHour != firstHour ||
      old.top != top ||
      old.columns != columns ||
      old.line != line ||
      old.label != label;
}
