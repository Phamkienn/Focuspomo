import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../core/dates.dart';
import '../../core/formats.dart';
import '../../theme/pomo_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/grouped.dart';
import '../../widgets/pill_segments.dart';
import '../../widgets/round_icon_button.dart';
import '../calendar/session_sheet.dart';
import 'focus_chart.dart';
import 'summary_stats.dart';
import 'tomato_grid.dart';

/// Statistics, below the timer: focus time, tomatoes and tasks for a day,
/// a week or a month, and totals since the start.
///
/// Closes with the button, a swipe down on the header, a pull down at the
/// top of the list, or Android's back gesture.
class SummaryScreen extends StatefulWidget {
  const SummaryScreen({
    super.key,
    required this.onClose,
    required this.onPull,
    required this.onRelease,
  });

  final VoidCallback onClose;

  /// The finger moved by this much (down is positive) while pulling.
  final ValueChanged<double> onPull;

  /// The pull ended at this speed (pixels per second, down is positive).
  final ValueChanged<double> onRelease;

  @override
  State<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends State<SummaryScreen> {
  SummarySpan _span = SummarySpan.week;

  /// A day in the period on screen; null means today.
  DateTime? _anchor;

  /// The chart's chosen day; null means today, or the period's last day.
  DateTime? _selected;

  bool _pulling = false;

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0) return false;
    if (n is OverscrollNotification && n.dragDetails != null) {
      if (n.overscroll < 0 || _pulling) {
        _pulling = true;
        widget.onPull(-n.overscroll);
      }
    } else if (n is ScrollUpdateNotification &&
        _pulling &&
        n.dragDetails != null) {
      widget.onPull(-(n.scrollDelta ?? 0));
    } else if (n is ScrollEndNotification && _pulling) {
      _pulling = false;
      widget.onRelease(n.dragDetails?.velocity.pixelsPerSecond.dy ?? 0);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final c = context.pomo;
    return Material(
      color: c.grouped,
      child: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: Listenable.merge([
            services.settings,
            services.timer.sessionsVersion,
          ]),
          builder: (context, _) {
            final now = services.clock.now().toLocal();
            final settings = services.settings.value;
            final today = logicalDay(now, settings.dayStartHour);
            final period = Period.of(
              _span,
              _anchor ?? today,
              firstWeekday: settings.firstWeekday,
              dayStartHour: settings.dayStartHour,
            );
            return Column(
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragUpdate: (d) => widget.onPull(d.delta.dy),
                  onVerticalDragEnd: (d) =>
                      widget.onRelease(d.velocity.pixelsPerSecond.dy),
                  child: _Header(
                    span: _span,
                    onClose: widget.onClose,
                    onSpan: (span) => setState(() {
                      _span = span;
                      _selected = null;
                    }),
                    onAdd: () => showSessionSheet(context),
                  ),
                ),
                Expanded(
                  child: NotificationListener<ScrollNotification>(
                    onNotification: _onScroll,
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 640),
                        child: ListView(
                          physics: const ClampingScrollPhysics(),
                          padding: EdgeInsets.only(
                            bottom: 32 + MediaQuery.paddingOf(context).bottom,
                          ),
                          children: _content(context, services, period, now),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  List<Widget> _content(
    BuildContext context,
    AppServices services,
    Period period,
    DateTime now,
  ) {
    final c = context.pomo;
    final hour = period.dayStartHour;
    final today = logicalDay(now, hour);
    final repo = services.sessions;
    final stats = PeriodStats(
      repo.between(period.start.toUtc(), period.end.toUtc()),
      // A renamed task shows its new name.
      nameOf: (s) => services.tasks.byId(s.taskId)?.name ?? s.taskName,
      dayStartHour: hour,
    );
    final ongoing = period.contains(today);

    // Compare like with like: as far into the last period as we are now.
    final previous = period.previous;
    final into = ongoing ? now.difference(period.start) : null;
    var prevEnd = into == null ? previous.end : previous.start.add(into);
    if (prevEnd.isAfter(previous.end)) prevEnd = previous.end;
    final prevSeconds = repo.focusedSecondsBetween(
      previous.start.toUtc(),
      prevEnd.toUtc(),
    );
    final change = percentChange(stats.seconds, prevSeconds);
    final comparedWith = period.span == SummarySpan.day && ongoing
        ? 'so với hôm qua'
        : period.comparedWith;

    // Daily average over the days so far.
    final daysSoFar = period.days.where((d) => !d.isAfter(today)).length;
    final average = daysSoFar == 0 ? 0 : stats.seconds ~/ daysSoFar;
    final prevAverage =
        repo.focusedSecondsBetween(
          previous.start.toUtc(),
          previous.end.toUtc(),
        ) ~/
        previous.days.length;

    final sevenDays = repo.focusedSecondsBetween(
      dayBegins(addDays(today, -6), hour).toUtc(),
      dayBegins(addDays(today, 1), hour).toUtc(),
    );
    final total = repo.totals();
    final run = streak(
      repo.completedStartsSince(dayBegins(addDays(today, -400), hour).toUtc()),
      today,
      dayStartHour: hour,
    );

    final days = period.days;
    final selected = _selected != null && period.contains(_selected!)
        ? _selected!
        : ongoing
        ? today
        : days.last;

    return [
      _PeriodStepper(
        label: period.label(today),
        onBack: () => setState(() {
          _anchor = previous.from;
          _selected = null;
        }),
        onForward: ongoing
            ? null
            : () => setState(() {
                final next = period.next;
                _anchor = next.contains(today) ? null : next.from;
                _selected = null;
              }),
      ),
      _Card(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _StatTile(
                  label: 'Tập trung',
                  value: _Duration(stats.seconds),
                  change: change,
                  note: comparedWith,
                ),
              ),
              _Divider(),
              Expanded(
                child: period.span == SummarySpan.day
                    ? _StatTile(
                        label: 'TB 7 ngày qua',
                        value: _Duration(sevenDays ~/ 7),
                      )
                    : _StatTile(
                        label: 'TB mỗi ngày',
                        value: _Duration(average),
                        change: percentChange(average, prevAverage),
                        note: period.comparedWith,
                      ),
              ),
            ],
          ),
          if (period.span != SummarySpan.day) ...[
            const SizedBox(height: 18),
            FocusChart(
              days: days,
              seconds: [for (final d in days) stats.secondsOn(d)],
              today: today,
              selected: selected,
              average: average > 0 ? average : null,
              onSelect: (d) => setState(() => _selected = d),
            ),
            const SizedBox(height: 4),
            Text(
              '${weekdayLong(selected)} ${dayMonth(selected)}: '
              '${durationLong(stats.secondsOn(selected))}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: c.textSecondary,
              ),
            ),
          ],
        ],
      ),
      _Card(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _StatTile(
                  label: 'Cà chua',
                  icon: const TomatoIcon(),
                  value: _Number(stats.completed),
                ),
              ),
              _Divider(),
              Expanded(
                child: _StatTile(
                  label: 'Dừng sớm',
                  icon: const TomatoIcon(sad: true),
                  value: _Number(stats.stopped),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (stats.completed + stats.stopped == 0)
            Text(
              period.span == SummarySpan.day && ongoing
                  ? 'Chưa có quả nào hôm nay. Bắt đầu một phiên nhé!'
                  : 'Không có quả nào trong khoảng này.',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: c.textSecondary,
              ),
            )
          else
            TomatoGrid(
              key: ValueKey(period),
              happy: stats.completed,
              sad: stats.stopped,
            ),
        ],
      ),
      if (stats.tasks.isNotEmpty) ...[
        const GroupTitle('Theo task'),
        GroupCard(
          children: [
            for (final t in stats.tasks) _TaskRow(share: t, of: stats.seconds),
          ],
        ),
      ],
      const GroupTitle('Từ trước đến nay'),
      _Card(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _StatTile(
                  label: 'Tổng giờ',
                  value: _Number((total.seconds / 3600).round(), unit: 'giờ'),
                ),
              ),
              _Divider(),
              Expanded(
                child: _StatTile(
                  label: 'Cà chua',
                  value: _Number(total.completed),
                ),
              ),
              _Divider(),
              Expanded(
                child: _StatTile(
                  label: 'Chuỗi ngày',
                  value: _Number(run, unit: 'ngày'),
                ),
              ),
            ],
          ),
        ],
      ),
    ];
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.span,
    required this.onClose,
    required this.onSpan,
    required this.onAdd,
  });

  final SummarySpan span;
  final VoidCallback onClose;
  final ValueChanged<SummarySpan> onSpan;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return Column(
      children: [
        // A grabber: this sheet can be pulled down.
        Container(
          margin: const EdgeInsets.only(top: 6),
          width: 36,
          height: 4,
          decoration: ShapeDecoration(
            color: c.textSecondary.withValues(alpha: 0.35),
            shape: const StadiumBorder(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
          child: Row(
            children: [
              RoundIconButton(
                icon: Icons.keyboard_arrow_down_rounded,
                tooltip: 'Đóng thống kê',
                onPressed: onClose,
                filled: true,
              ),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 260),
                    child: PillSegments<SummarySpan>(
                      expanded: true,
                      segments: {
                        for (final s in SummarySpan.values) s: s.label,
                      },
                      selected: span,
                      onChanged: onSpan,
                    ),
                  ),
                ),
              ),
              RoundIconButton(
                icon: Icons.add_rounded,
                tooltip: 'Thêm phiên',
                onPressed: onAdd,
                filled: true,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Semantics(
              header: true,
              child: Text(
                'Thống kê',
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                  color: c.textPrimary,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// ‹ Tuần 49 · 30/11 – 6/12 ›
class _PeriodStepper extends StatelessWidget {
  const _PeriodStepper({
    required this.label,
    required this.onBack,
    required this.onForward,
  });

  final String label;
  final VoidCallback onBack;
  final VoidCallback? onForward;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Trước',
            icon: const Icon(Icons.chevron_left_rounded),
            color: c.textSecondary,
            onPressed: onBack,
          ),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: c.textSecondary,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Sau',
            icon: const Icon(Icons.chevron_right_rounded),
            color: c.textSecondary,
            onPressed: onForward,
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: GroupCard(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ],
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 64,
    margin: const EdgeInsets.symmetric(horizontal: 14),
    color: context.pomo.textSecondary.withValues(alpha: 0.18),
  );
}

/// A label, a big value and, optionally, its change from last time.
class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    this.icon,
    this.change,
    this.note,
  });

  final String label;
  final Widget value;
  final Widget? icon;
  final int? change;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final change = this.change;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: c.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              if (icon != null) ...[icon!, const SizedBox(width: 6)],
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: value,
                ),
              ),
            ],
          ),
          if (change != null) ...[
            const SizedBox(height: 2),
            _Change(change: change, note: note),
          ],
        ],
      ),
    );
  }
}

/// ▲ 20% (pink) or ▼ 15% (grey), with what it compares with.
class _Change extends StatelessWidget {
  const _Change({required this.change, this.note});

  final int change;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final up = change >= 0;
    final color = up ? PomoTokens.deltaUp : c.textSecondary;
    return Semantics(
      label: '${up ? 'tăng' : 'giảm'} ${change.abs()}% ${note ?? ''}',
      excludeSemantics: true,
      child: Text.rich(
        TextSpan(
          children: [
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Icon(
                up
                    ? Icons.arrow_drop_up_rounded
                    : Icons.arrow_drop_down_rounded,
                size: 22,
                color: color,
              ),
            ),
            TextSpan(
              text: '${change.abs()}%',
              style: TextStyle(color: color, fontWeight: FontWeight.w900),
            ),
            if (note != null) TextSpan(text: ' $note'),
          ],
        ),
        maxLines: 2,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: c.textSecondary,
        ),
      ),
    );
  }
}

/// "6 giờ 35 phút" with big digits and small words.
class _Duration extends StatelessWidget {
  const _Duration(this.seconds);

  final int seconds;

  @override
  Widget build(BuildContext context) {
    final minutes = (seconds / 60).round();
    final h = minutes ~/ 60, m = minutes % 60;
    return _BigText([
      if (h > 0) ...[('$h', true), (' giờ ', false)],
      if (m > 0 || h == 0) ...[('$m', true), (' phút', false)],
    ]);
  }
}

class _Number extends StatelessWidget {
  const _Number(this.value, {this.unit});

  final int value;
  final String? unit;

  @override
  Widget build(BuildContext context) =>
      _BigText([('$value', true), if (unit != null) (' $unit', false)]);
}

class _BigText extends StatelessWidget {
  const _BigText(this.parts);

  /// (text, is a number).
  final List<(String, bool)> parts;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return Text.rich(
      TextSpan(
        children: [
          for (final (text, number) in parts)
            TextSpan(
              text: text,
              style: number
                  ? TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w900,
                      color: c.textPrimary,
                    )
                  : TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: c.textSecondary,
                    ),
            ),
        ],
      ),
      maxLines: 1,
    );
  }
}

/// A task's name, time, tomatoes and share of the period, with a bar.
class _TaskRow extends StatelessWidget {
  const _TaskRow({required this.share, required this.of});

  final TaskShare share;
  final int of;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final part = of == 0 ? 0.0 : share.seconds / of;
    final tomatoes = share.completed == 0
        ? ''
        : ' · ${share.completed} cà chua';
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: Color(share.color),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    share.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: c.textPrimary,
                    ),
                  ),
                ),
                Text(
                  '${(part * 100).round()}%',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: c.textPrimary,
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(left: 22, top: 2, bottom: 8),
              child: Text(
                '${durationLong(share.seconds)}$tomatoes',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: c.textSecondary,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 22),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: SizedBox(
                  height: 8,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: ColoredBox(
                          color: c.textSecondary.withValues(alpha: 0.12),
                        ),
                      ),
                      FractionallySizedBox(
                        widthFactor: part.clamp(0.0, 1.0),
                        heightFactor: 1,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Color(share.color),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
