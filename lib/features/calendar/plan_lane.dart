import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../core/formats.dart';
import '../../domain/schedule.dart';
import '../../theme/pomo_theme.dart';
import '../notion/day_plan.dart';
import '../notion/notion_controller.dart';
import 'timeline.dart';

/// The Notion plan of the days on screen, above the timeline, like the
/// all-day events of a calendar: a Schedule row has a day and a length, but
/// usually no time.
///
/// One day: a card per session with its blocks (done ones ticked off) and
/// a bar of their lengths. A week: a small bar and count under each day.
/// Tapping opens that day's sessions.
class PlanLane extends StatelessWidget {
  const PlanLane({super.key, required this.days, required this.onOpen});

  /// The days on screen, lined up with the timeline's columns.
  final List<DateTime> days;
  final ValueChanged<DateTime> onOpen;

  @override
  Widget build(BuildContext context) {
    final notion = AppScope.of(context).notion;
    if (!notion.connected) return const SizedBox.shrink();
    final perDay = [for (final d in days) notion.entriesOn(d)];
    if (perDay.every((e) => e.isEmpty)) return const SizedBox.shrink();
    final c = context.pomo;
    // Measured out here: no LayoutBuilder may sit under IntrinsicHeight.
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth - Timeline.gutter - Timeline.rightPadding;
        return _lane(c, notion, perDay, width);
      },
    );
  }

  Widget _lane(
    PomoColors c,
    NotionController notion,
    List<List<ScheduleEntry>> perDay,
    double width,
  ) {
    return Padding(
      padding: const EdgeInsets.only(right: Timeline.rightPadding, bottom: 6),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: Timeline.gutter,
              child: Tooltip(
                message: 'Kế hoạch từ Notion',
                child: Icon(
                  Icons.checklist_rounded,
                  size: 20,
                  color: c.textSecondary,
                ),
              ),
            ),
            if (days.length == 1)
              Expanded(
                child: _DayCards(
                  width: width,
                  day: days.single,
                  entries: perDay.single,
                  notion: notion,
                  onOpen: onOpen,
                ),
              )
            else
              for (var i = 0; i < days.length; i++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: perDay[i].isEmpty
                        ? const SizedBox.shrink()
                        : _WeekCell(
                            roomy: width / days.length - 4 >= 96,
                            day: days[i],
                            entries: perDay[i],
                            notion: notion,
                            onTap: () => onOpen(days[i]),
                          ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

/// The sessions of one day, side by side (two at most; "+N" for more).
class _DayCards extends StatelessWidget {
  const _DayCards({
    required this.width,
    required this.day,
    required this.entries,
    required this.notion,
    required this.onOpen,
  });

  final double width;
  final DateTime day;
  final List<ScheduleEntry> entries;
  final NotionController notion;
  final ValueChanged<DateTime> onOpen;

  @override
  Widget build(BuildContext context) {
    return Builder(
      builder: (context) {
        final fit = math.max(1, (width / 260).floor());
        final shown = entries.length <= fit
            ? entries
            : entries.take(math.max(1, fit - 1)).toList();
        final more = entries.length - shown.length;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final e in shown)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: _PlanCard(
                    entry: e,
                    notion: notion,
                    onTap: () => onOpen(day),
                  ),
                ),
              ),
            if (more > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: _MoreCard(count: more, onTap: () => onOpen(day)),
              ),
          ],
        );
      },
    );
  }
}

/// "+2": more sessions than fit.
class _MoreCard extends StatelessWidget {
  const _MoreCard({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return Material(
      color: c.surface,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Center(
            child: Text(
              '+$count',
              semanticsLabel: 'Thêm $count buổi',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w900,
                color: c.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Counts for a session (or several): blocks done of all, minutes left.
({int done, int total, int left}) _counts(List<PlannedBlock> blocks) {
  var done = 0, left = 0;
  for (final b in blocks) {
    if (b.done) {
      done++;
    } else {
      left += b.minutes;
    }
  }
  return (done: done, total: blocks.length, left: left);
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.entry,
    required this.notion,
    required this.onTap,
  });

  final ScheduleEntry entry;
  final NotionController notion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final blocks = notion.blocksOf(entry);
    final n = _counts(blocks);
    final finished = n.done == n.total;
    final at = entry.at;
    final onlyPage = blocks.length == 1 && blocks.single.wholePage;
    final detail = TextStyle(
      fontSize: 12.5,
      fontWeight: FontWeight.w700,
      color: c.textSecondary,
      height: 1.2,
    );
    final String names;
    if (!onlyPage) {
      names = '';
    } else if (!entry.todosRead) {
      names = notion.syncing ? 'Đang đọc to-do…' : 'Chưa đọc to-do';
    } else {
      names = 'Cả trang là một block';
    }
    final label = [
      entry.title,
      if (at != null) 'lúc ${hourMinute(at)}',
      if (finished) 'đã xong' else '${n.done} trên ${n.total} block xong',
      for (final b in blocks)
        if (!b.wholePage) '${b.name}${b.done ? ' xong' : ''}',
      if (!finished && n.left > 0) 'còn ${n.left} phút',
    ].join(', ');
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            if (at != null)
                              TextSpan(
                                text: '${hourMinute(at)}  ',
                                style: detail.copyWith(fontSize: 13.5),
                              ),
                            TextSpan(text: entry.title),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w900,
                          color: c.textPrimary,
                          height: 1.2,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (finished)
                      Icon(
                        Icons.task_alt_rounded,
                        size: 18,
                        color: c.buttonPrimary,
                      )
                    else
                      Text('${n.done}/${n.total}', style: detail),
                  ],
                ),
                const SizedBox(height: 7),
                SegmentBar(blocks: blocks, height: 7),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: onlyPage
                          ? Text(names, maxLines: 1, style: detail)
                          : _Names(blocks: blocks, style: detail),
                    ),
                    if (!finished && n.left > 0) ...[
                      const SizedBox(width: 8),
                      Text('còn ${n.left} phút', style: detail),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "• Vocabulary  • Listening": the blocks' names by their tag's dot, done
/// ones struck through.
class _Names extends StatelessWidget {
  const _Names({required this.blocks, required this.style});

  final List<PlannedBlock> blocks;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return Text.rich(
      TextSpan(
        children: [
          for (final (i, b) in blocks.indexed) ...[
            if (i > 0) const TextSpan(text: '   '),
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: const EdgeInsets.only(right: 5),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: b.color == null
                        ? c.textSecondary.withValues(alpha: 0.5)
                        : Color(b.color!),
                    shape: BoxShape.circle,
                  ),
                  child: const SizedBox.square(dimension: 8),
                ),
              ),
            ),
            TextSpan(
              text: b.name,
              style: b.done
                  ? TextStyle(
                      decoration: TextDecoration.lineThrough,
                      color: c.textSecondary.withValues(alpha: 0.7),
                    )
                  : TextStyle(color: c.textPrimary),
            ),
          ],
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }
}

/// A day of the week view: a bar of its blocks and how many are done.
class _WeekCell extends StatelessWidget {
  const _WeekCell({
    required this.roomy,
    required this.day,
    required this.entries,
    required this.notion,
    required this.onTap,
  });

  /// Wide enough for the title and the minutes left.
  final bool roomy;
  final DateTime day;
  final List<ScheduleEntry> entries;
  final NotionController notion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final blocks = [for (final e in entries) ...notion.blocksOf(e)];
    final n = _counts(blocks);
    final finished = n.done == n.total;
    final detail = TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w800,
      color: c.textSecondary,
      height: 1.15,
    );
    return Semantics(
      button: true,
      label:
          '${weekdayLong(day)} ${dayMonth(day)}: ${entries.length} buổi, '
          '${finished ? 'đã xong' : '${n.done} trên ${n.total} block xong'}',
      excludeSemantics: true,
      child: Material(
        color: c.surface,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Builder(
            builder: (context) {
              return Padding(
                padding: EdgeInsets.fromLTRB(
                  roomy ? 7 : 4,
                  5,
                  roomy ? 7 : 4,
                  5,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (roomy) ...[
                      Text(
                        entries.length == 1
                            ? entries.single.title
                            : '${entries.first.title} +${entries.length - 1}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w900,
                          color: c.textPrimary,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 4),
                    ],
                    SegmentBar(blocks: blocks, height: 5),
                    const SizedBox(height: 3),
                    if (finished)
                      Icon(
                        Icons.task_alt_rounded,
                        size: 14,
                        color: c.buttonPrimary,
                      )
                    else
                      Text(
                        roomy && n.left > 0
                            ? '${n.done}/${n.total} · ${n.left}p'
                            : '${n.done}/${n.total}',
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                        softWrap: false,
                        textAlign: TextAlign.center,
                        style: detail,
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// The blocks of a day side by side, as long as their planned minutes, in
/// their tag's color: solid when done, pale while still to do.
class SegmentBar extends StatelessWidget {
  const SegmentBar({super.key, required this.blocks, required this.height});

  final List<PlannedBlock> blocks;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, b) in blocks.indexed) ...[
            if (i > 0) const SizedBox(width: 2),
            Expanded(
              flex: math.max(b.minutes, 10),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: (b.color == null ? c.textSecondary : Color(b.color!))
                      .withValues(alpha: b.done ? 1 : 0.28),
                  borderRadius: BorderRadius.circular(height / 2),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
