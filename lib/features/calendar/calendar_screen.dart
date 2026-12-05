import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../core/dates.dart';
import '../../core/formats.dart';
import '../../theme/pomo_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/pill_segments.dart';
import '../../widgets/round_icon_button.dart';
import '../notion/day_plan.dart';
import '../notion/notion_controller.dart';
import '../notion/today_sheet.dart';
import 'plan_lane.dart';
import 'session_group_sheet.dart';
import 'session_sheet.dart';
import 'timeline.dart';

/// How many days the calendar shows side by side.
enum CalendarSpan {
  day(1, 'Ngày'),
  week(7, 'Tuần');

  const CalendarSpan(this.days, this.label);

  final int days;
  final String label;
}

/// The focus sessions on a timeline (to the right of the timer).
///
/// One day on phones, the whole week on tablets and Windows. Back-to-back
/// sessions of a task make one block. Tap a block to change or delete its
/// sessions; "+" adds one done without the timer.
///
/// With Notion connected, each day's Schedule sessions sit above the
/// timeline ([PlanLane]) and the blocks still to study are dashed on it;
/// the days ahead can be opened too, up to a month.
class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key, required this.onBack});

  /// Back to the timer (to the left of this screen).
  final VoidCallback onBack;

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  /// Null until the user picks one: then it depends on the screen width.
  CalendarSpan? _span;

  /// The day in focus (local midnight). Null means today.
  DateTime? _day;

  /// The days whose to-dos were asked for last.
  String? _asked;

  /// Reads the to-dos of [days] when they are not in the local copy (a
  /// day further away than a week).
  void _readSoon(NotionController notion, List<DateTime> days) {
    if (!notion.connected) return;
    final key = days.map((d) => d.toIso8601String()).join(',');
    if (key == _asked) return;
    _asked = key;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) notion.readDays(days);
    });
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    return Material(
      color: context.pomo.grouped,
      child: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([
            services.settings,
            services.timer.sessionsVersion,
            services.notion,
          ]),
          builder: (context, _) => LayoutBuilder(
            builder: (context, box) => _page(context, services, box.maxWidth),
          ),
        ),
      ),
    );
  }

  Widget _page(BuildContext context, AppServices services, double width) {
    final now = services.clock.now().toLocal();
    final hour = services.settings.value.dayStartHour;
    final today = logicalDay(now, hour);
    final notion = services.notion;
    // The plan can be seen ahead; sessions only up to today.
    final latest = notion.connected
        ? addDays(today, NotionController.aheadDays)
        : today;
    final day = _day == null || _day!.isAfter(latest) ? today : _day!;
    final wide = width >= 600;
    final span = _span ?? (wide ? CalendarSpan.week : CalendarSpan.day);
    final weekStart = startOfWeek(
      day,
      firstWeekday: services.settings.value.firstWeekday,
    );
    final week = [for (var i = 0; i < 7; i++) addDays(weekStart, i)];
    final days = switch (span) {
      CalendarSpan.day => [day],
      CalendarSpan.week => week,
    };
    // From the day before: a session that crossed into the first day
    // shows too.
    final begins = dayBegins(days.first, hour);
    final ends = dayBegins(addDays(days.last, 1), hour);
    final sessions = services.sessions.between(
      dayBegins(addDays(days.first, -1), hour).toUtc(),
      ends.toUtc(),
    );
    final empty = !sessions.any(
      (s) =>
          s.end.toLocal().isAfter(begins) && s.start.toLocal().isBefore(ends),
    );
    final hasPlan =
        notion.connected && days.any((d) => notion.entriesOn(d).isNotEmpty);
    final plans = notion.connected
        ? [for (final d in days) ...notion.slotsFor(d, now: now, today: today)]
        : const <PlanSlot>[];
    final ahead = day.isAfter(today);
    _readSoon(notion, days);
    void openPlan(DateTime d) => showTodaySheet(context, day: d);

    void show(DateTime d, {CalendarSpan? as}) => setState(() {
      _day = isSameDay(d, today) ? null : d;
      if (as != null) _span = as;
    });

    return Column(
      children: [
        _Header(
          day: day,
          span: span,
          wide: wide,
          onBack: widget.onBack,
          onSpan: (s) => setState(() => _span = s),
          onAdd: ahead ? null : () => showSessionSheet(context, day: day),
        ),
        _WeekStepper(
          weekStart: weekStart,
          canGoForward: !addDays(weekStart, 7).isAfter(latest),
          onStep: (weeks) {
            final next = addDays(day, 7 * weeks);
            show(next.isAfter(latest) ? latest : next);
          },
          onToday: isSameDay(day, today) ? null : () => show(today),
        ),
        _DayStrip(
          week: week,
          inView: days,
          today: today,
          latest: latest,
          // In the week view a day opens on its own.
          onTap: (d) =>
              show(d, as: span == CalendarSpan.week ? CalendarSpan.day : null),
        ),
        PlanLane(days: days, onOpen: openPlan),
        Expanded(
          child: Stack(
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: Timeline(
                  key: ValueKey('${span.name} ${days.first} $hour'),
                  days: days,
                  dayStartHour: hour,
                  sessions: sessions,
                  plans: plans,
                  onTapPlan: (p) => openPlan(p.day),
                  now: () => services.clock.now().toLocal(),
                  onTapGroup: (g) => g.isSingle
                      ? showSessionSheet(context, session: g.first)
                      : showSessionGroupSheet(context, g),
                ),
              ),
              // The plan above says enough about a day without sessions.
              if (empty && !hasPlan)
                Positioned(
                  top: 18,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: Center(
                      child: _EmptyNote(
                        ahead && span == CalendarSpan.day
                            ? 'Không có kế hoạch cho ngày này'
                            : span == CalendarSpan.day
                            ? 'Chưa có phiên nào trong ngày này'
                            : 'Chưa có phiên nào trong những ngày này',
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.day,
    required this.span,
    required this.wide,
    required this.onBack,
    required this.onSpan,
    required this.onAdd,
  });

  final DateTime day;
  final CalendarSpan span;
  final bool wide;
  final VoidCallback onBack;
  final ValueChanged<CalendarSpan> onSpan;

  /// Null on a day ahead: sessions are only added once done.
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: Row(
        children: [
          RoundIconButton(
            icon: Icons.arrow_back_rounded,
            tooltip: 'Về đồng hồ',
            onPressed: onBack,
            filled: true,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Semantics(
              header: true,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: 'Tháng ${day.month} '),
                      TextSpan(
                        text: '${day.year}',
                        style: TextStyle(color: c.textSecondary),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                    color: c.textPrimary,
                  ),
                ),
              ),
            ),
          ),
          // Keeps the year clear of the span control.
          const SizedBox(width: 12),
          if (wide)
            PillSegments<CalendarSpan>(
              segments: {for (final s in CalendarSpan.values) s: s.label},
              selected: span,
              onChanged: onSpan,
            )
          else
            _SpanMenu(span: span, onChanged: onSpan),
          const SizedBox(width: 8),
          RoundIconButton(
            icon: Icons.add_rounded,
            tooltip: 'Thêm phiên',
            onPressed: onAdd,
            filled: true,
          ),
        ],
      ),
    );
  }
}

/// "Ngày ⌄" on phones: a small menu instead of segments.
class _SpanMenu extends StatelessWidget {
  const _SpanMenu({required this.span, required this.onChanged});

  final CalendarSpan span;
  final ValueChanged<CalendarSpan> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return PopupMenuButton<CalendarSpan>(
      initialValue: span,
      tooltip: 'Số ngày hiện',
      onSelected: onChanged,
      position: PopupMenuPosition.under,
      color: c.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      itemBuilder: (context) => [
        for (final s in CalendarSpan.values)
          PopupMenuItem(
            value: s,
            child: Text(
              s.label,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: c.textPrimary,
              ),
            ),
          ),
      ],
      child: Container(
        height: 40,
        padding: const EdgeInsets.only(left: 14, right: 8),
        decoration: ShapeDecoration(
          color: c.surface,
          shape: const StadiumBorder(),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              span.label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: c.textPrimary,
              ),
            ),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 22,
              color: c.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

/// ‹ Tuần 49 · 30/11 – 6/12 ›, and "Hôm nay" when away from today.
class _WeekStepper extends StatelessWidget {
  const _WeekStepper({
    required this.weekStart,
    required this.canGoForward,
    required this.onStep,
    required this.onToday,
  });

  final DateTime weekStart;
  final bool canGoForward;
  final ValueChanged<int> onStep;
  final VoidCallback? onToday;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final weekEnd = addDays(weekStart, 6);
    // The middle day decides the week number, whichever day starts it.
    final number = isoWeekNumber(addDays(weekStart, 3));
    final onToday = this.onToday;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Container(
              decoration: ShapeDecoration(
                color: c.surface,
                shape: const StadiumBorder(),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Tuần trước',
                    icon: const Icon(Icons.chevron_left_rounded),
                    color: c.textPrimary,
                    visualDensity: VisualDensity.compact,
                    onPressed: () => onStep(-1),
                  ),
                  Flexible(
                    child: Text(
                      'Tuần $number · ${dayMonth(weekStart)} – ${dayMonth(weekEnd)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: c.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tuần sau',
                    icon: const Icon(Icons.chevron_right_rounded),
                    color: c.textPrimary,
                    visualDensity: VisualDensity.compact,
                    onPressed: canGoForward ? () => onStep(1) : null,
                  ),
                ],
              ),
            ),
          ),
          if (onToday != null) ...[
            const SizedBox(width: 8),
            TextButton(
              onPressed: onToday,
              style: TextButton.styleFrom(
                foregroundColor: PomoTokens.today,
                textStyle: const TextStyle(
                  fontFamily: PomoTheme.fontFamily,
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                ),
              ),
              child: const Text('Hôm nay'),
            ),
          ],
        ],
      ),
    );
  }
}

/// The week's days. Today is red; the days on screen are raised.
class _DayStrip extends StatelessWidget {
  const _DayStrip({
    required this.week,
    required this.inView,
    required this.today,
    required this.latest,
    required this.onTap,
  });

  final List<DateTime> week;
  final List<DateTime> inView;
  final DateTime today;

  /// The last day that can be opened (today, or a month ahead with Notion).
  final DateTime latest;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      // Lined up with the timeline's day columns.
      padding: const EdgeInsets.only(
        left: Timeline.gutter,
        right: Timeline.rightPadding,
        bottom: 4,
      ),
      child: Row(
        children: [
          for (final d in week)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: _DayChip(
                  day: d,
                  isToday: isSameDay(d, today),
                  inView: inView.any((v) => isSameDay(v, d)),
                  future: d.isAfter(today),
                  enabled: !d.isAfter(latest),
                  onTap: () => onTap(d),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({
    required this.day,
    required this.isToday,
    required this.inView,
    required this.future,
    required this.enabled,
    required this.onTap,
  });

  final DateTime day;
  final bool isToday;
  final bool inView;
  final bool future;

  /// A day ahead can be opened when the Notion plan reaches it.
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final Color fill, ink;
    if (isToday) {
      fill = PomoTokens.today;
      ink = const Color(0xFFFFFFFF);
    } else if (inView) {
      fill = dark ? c.pill : c.surface;
      ink = c.textPrimary;
    } else {
      fill = c.textSecondary.withValues(alpha: 0.08);
      ink = c.textSecondary.withValues(
        alpha: !enabled
            ? 0.45
            : future
            ? 0.8
            : 1,
      );
    }
    return Semantics(
      button: enabled,
      selected: inView,
      label:
          '${weekdayLong(day)} ${dayMonth(day)}${isToday ? ', hôm nay' : ''}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onTap : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: 52,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(14),
            boxShadow: inView && !isToday && !dark
                ? const [
                    BoxShadow(
                      color: Color(0x12000000),
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                weekdayShort(day),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: ink.withValues(alpha: ink.a * 0.8),
                ),
              ),
              Text(
                '${day.day}',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  color: ink,
                  height: 1.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyNote extends StatelessWidget {
  const _EmptyNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: ShapeDecoration(
        color: c.surface.withValues(alpha: 0.92),
        shape: const StadiumBorder(),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          color: c.textSecondary,
        ),
      ),
    );
  }
}
