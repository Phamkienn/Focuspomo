import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../core/dates.dart';
import '../../core/formats.dart';
import '../../domain/cycle_planner.dart';
import '../../domain/schedule.dart';
import '../../domain/session_run.dart';
import '../../domain/task.dart';
import '../../domain/timer_engine.dart';
import '../../theme/pomo_theme.dart';
import '../../theme/tokens.dart';
import 'day_plan.dart';
import 'notion_controller.dart';
import 'notion_screen.dart';

/// "Hôm nay": today's study sessions from the Notion Schedule, with the
/// suggested cycle splits and "Bắt đầu cả buổi".
///
/// With [day] (from the calendar), the sessions of that day instead; they
/// can be started too, ahead of time or late.
Future<void> showTodaySheet(BuildContext context, {DateTime? day}) {
  final notion = AppScope.of(context).notion;
  if (day != null) {
    notion.readDays([day]);
  } else if (notion.connected && !notion.syncing) {
    notion.sync();
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: context.pomo.grouped,
    constraints: const BoxConstraints(maxWidth: 600),
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, scroll) => _TodaySheet(scroll: scroll, day: day),
    ),
  );
}

/// "15–20 phút".
String minutesText((int, int) m) =>
    m.$1 == m.$2 ? '${m.$1} phút' : '${m.$1}–${m.$2} phút';

class _TodaySheet extends StatefulWidget {
  const _TodaySheet({required this.scroll, this.day});

  final ScrollController scroll;

  /// Another day than today, from the calendar.
  final DateTime? day;

  @override
  State<_TodaySheet> createState() => _TodaySheetState();
}

class _TodaySheetState extends State<_TodaySheet> {
  /// Splits picked here, by block key.
  final _choices = <String, SplitOption>{};

  void _snack(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<PomoTask?> _askTag(ScheduleBlock block) {
    final services = AppScope.of(context);
    final c = context.pomo;
    return showDialog<PomoTask>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text('“${block.name}” thuộc tag nào?'),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              'App nhớ lựa chọn này cho các block cùng tên.',
              style: TextStyle(color: c.textSecondary),
            ),
          ),
          for (final task in services.tasks.tasks)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(task),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 8,
                    backgroundColor: Color(task.colorValue),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      task.name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _chooseTag(ScheduleBlock block) async {
    final task = await _askTag(block);
    if (task == null || !mounted) return;
    AppScope.of(context).notion.rememberTag(block.name, task);
    setState(() {});
  }

  /// Runs [blocks] of [entry] one after another.
  Future<void> _start(ScheduleEntry entry, List<ScheduleBlock> blocks) async {
    final services = AppScope.of(context);
    final notion = services.notion;
    final timer = services.timer;
    if (timer.state.phase != TimerPhase.idle) {
      _snack('Đồng hồ đang chạy. Dừng hoặc xong cycle này trước đã.');
      return;
    }
    for (final b in blocks) {
      if (notion.tagFor(entry, b) != null) continue;
      final task = await _askTag(b);
      if (task == null || !mounted) return;
      notion.rememberTag(b.name, task);
    }
    final run = notion.plan(entry, blocks, choices: _choices);
    if (run == null || !mounted) return;
    for (final b in blocks) {
      final choice = _choices[b.key(entry.pageId)];
      if (choice != null) notion.rememberSplit(b, choice);
    }
    if (!timer.startRun(run)) return;
    final navigator = Navigator.of(context);
    if (run.blocks.length < blocks.length) {
      _snack(
        'Chạy ${run.blocks.length} block đầu (tối đa '
        '${SessionRun.maxCycles} cycle một lần).',
      );
    }
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final notion = services.notion;
    final c = context.pomo;
    return ListenableBuilder(
      listenable: Listenable.merge([notion, services.timer, services.tasks]),
      builder: (context, _) {
        if (!notion.connected) {
          return ListView(
            controller: widget.scroll,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            children: [
              _Title(title: 'Hôm nay', subtitle: 'Chưa kết nối Notion'),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => openNotion(context),
                icon: const Icon(Icons.link_rounded),
                label: const Text('Kết nối Notion Schedule'),
              ),
            ],
          );
        }
        final plan = notion.today();
        final idle = services.timer.state.phase == TimerPhase.idle;
        final at = notion.syncedAt;
        final day = widget.day;
        final other = day != null && !isSameDay(day, plan.day);
        final subtitle = [
          if (!other)
            '${weekdayLong(plan.day)} ${dayMonth(plan.day)}'
          else if (day.isBefore(plan.day))
            'đã qua ${plan.day.difference(day).inDays} ngày'
          else
            'còn ${day.difference(plan.day).inDays} ngày',
          if (notion.syncing)
            'đang đồng bộ…'
          else if (at != null)
            'sync ${hourMinute(at.toLocal())}',
          if (notion.pending > 0) '${notion.pending} thay đổi chờ gửi',
        ].join(' · ');
        Widget entryCard(ScheduleEntry e) => _EntryCard(
          key: ValueKey('entry-${e.pageId}'),
          entry: e,
          notion: notion,
          choices: _choices,
          canStart: idle,
          onChoose: (block, option) =>
              setState(() => _choices[block.key(e.pageId)] = option),
          onChooseTag: _chooseTag,
          onStart: (blocks) => _start(e, blocks),
        );
        if (other) {
          final entries = notion.entriesOn(day);
          return ListView(
            controller: widget.scroll,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              _Title(
                title: '${weekdayLong(day)} ${dayMonth(day)}',
                subtitle: subtitle,
              ),
              if (notion.problem != null)
                _Note(text: notion.problem!, color: PomoTokens.today),
              for (final goal in notion.goalsOn(day))
                _GoalBanner(goal: goal, today: plan.day),
              if (entries.isEmpty)
                _Note(
                  text: 'Ngày này không có buổi nào trong Schedule.',
                  color: c.textSecondary,
                ),
              for (final e in entries) entryCard(e),
            ],
          );
        }
        return ListView(
          controller: widget.scroll,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          children: [
            _Title(
              title: 'Hôm nay',
              subtitle: subtitle,
              trailing: IconButton(
                tooltip: 'Đồng bộ lại',
                icon: const Icon(Icons.sync_rounded),
                onPressed: notion.syncing ? null : notion.sync,
              ),
            ),
            if (notion.problem != null)
              _Note(text: notion.problem!, color: PomoTokens.today),
            for (final goal in plan.goals)
              _GoalBanner(goal: goal, today: plan.day),
            if (plan.today.isEmpty && plan.overdue.isEmpty)
              _Note(
                text: plan.upcoming.isEmpty
                    ? 'Hôm nay không có buổi nào trong Schedule.'
                    : 'Hôm nay không có buổi nào. Buổi gần nhất ở dưới.',
                color: c.textSecondary,
              ),
            for (final e in plan.today) entryCard(e),
            if (plan.overdue.isNotEmpty) ...[
              const _Section('Còn lại từ trước'),
              for (final e in plan.overdue) entryCard(e),
            ],
            if (plan.upcoming.isNotEmpty) ...[
              _Section(
                'Sắp tới · ${weekdayLong(plan.upcoming.first.day)} '
                '${dayMonth(plan.upcoming.first.day)}',
              ),
              for (final e in plan.upcoming) entryCard(e),
            ],
          ],
        );
      },
    );
  }
}

class _Title extends StatelessWidget {
  const _Title({required this.title, required this.subtitle, this.trailing});

  final String title;
  final String subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 0, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                    color: c.textPrimary,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: c.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 20, 8, 8),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w800,
        color: context.pomo.textSecondary,
      ),
    ),
  );
}

class _Note extends StatelessWidget {
  const _Note({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
    child: Text(
      text,
      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: color),
    ),
  );
}

class _GoalBanner extends StatelessWidget {
  const _GoalBanner({required this.goal, required this.today});

  final ScheduleEntry goal;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final end = goal.endDay!;
    final String when;
    if (today.isBefore(goal.day)) {
      final n = goal.day.difference(today).inDays;
      when = 'bắt đầu sau $n ngày';
    } else {
      final n = addDays(end, 1).difference(today).inDays;
      when = n <= 1 ? 'hôm nay là ngày cuối' : 'còn $n ngày';
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Icon(Icons.flag_rounded, color: c.textSecondary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  goal.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: c.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                when,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: c.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({
    super.key,
    required this.entry,
    required this.notion,
    required this.choices,
    required this.canStart,
    required this.onChoose,
    required this.onChooseTag,
    required this.onStart,
  });

  final ScheduleEntry entry;
  final NotionController notion;
  final Map<String, SplitOption> choices;
  final bool canStart;
  final void Function(ScheduleBlock block, SplitOption option) onChoose;
  final ValueChanged<ScheduleBlock> onChooseTag;
  final ValueChanged<List<ScheduleBlock>> onStart;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final shown = entry.blocks.isEmpty ? entry.openBlocks : entry.blocks;
    final open = [
      for (final b in entry.openBlocks)
        if (!notion.isDone(entry, b)) b,
    ];
    var focus = 0, breaks = 0, cycles = 0, lastBreak = 0;
    for (final b in open) {
      final tag = notion.tagFor(entry, b);
      final split =
          choices[b.key(entry.pageId)] ??
          (tag == null ? null : notion.splitFor(b, tag));
      if (split != null) {
        focus += split.focusTotal;
        cycles += split.cycles;
        breaks += split.breakMinutes * split.cycles;
        lastBreak = split.breakMinutes;
      } else {
        focus += b.minutes?.$2 ?? 0;
        cycles++;
        lastBreak = 0;
      }
    }
    // No break after the very last cycle.
    final wall = focus + breaks - lastBreak;
    final finished = open.isEmpty;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Material(
        color: c.surface,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      entry.title,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: c.textPrimary,
                      ),
                    ),
                  ),
                  if (finished)
                    Icon(Icons.task_alt_rounded, color: c.buttonPrimary),
                ],
              ),
            ),
            for (final b in shown)
              _BlockRow(
                entry: entry,
                block: b,
                notion: notion,
                choice: choices[b.key(entry.pageId)],
                canStart: canStart,
                onChoose: (o) => onChoose(b, o),
                onChooseTag: () => onChooseTag(b),
                onStart: () => onStart([b]),
              ),
            if (!finished)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    Text(
                      '${open.length} block · $cycles cycle · $focus phút học'
                      '${wall > focus ? ' · ~$wall phút cả nghỉ' : ''}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: c.textSecondary,
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: canStart ? () => onStart(open) : null,
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Bắt đầu cả buổi'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _BlockRow extends StatelessWidget {
  const _BlockRow({
    required this.entry,
    required this.block,
    required this.notion,
    required this.choice,
    required this.canStart,
    required this.onChoose,
    required this.onChooseTag,
    required this.onStart,
  });

  final ScheduleEntry entry;
  final ScheduleBlock block;
  final NotionController notion;
  final SplitOption? choice;
  final bool canStart;
  final ValueChanged<SplitOption> onChoose;
  final VoidCallback onChooseTag;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final done = notion.isDone(entry, block);
    final tag = notion.tagFor(entry, block);
    final minutes = block.minutes;
    final options = tag == null ? null : notion.splitsFor(block, tag);
    final split = choice ?? (tag == null ? null : notion.splitFor(block, tag));
    return InkWell(
      onTap: done || !canStart ? null : onStart,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 8, 10, 8),
        child: Row(
          children: [
            Icon(
              done ? Icons.check_circle_rounded : Icons.circle_outlined,
              size: 22,
              color: done ? c.buttonPrimary : c.textSecondary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    block.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: done ? c.textSecondary : c.textPrimary,
                      decoration: done ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _TagChip(
                        tag: tag,
                        named:
                            tag == null ||
                            ScheduleText.key(tag.name) !=
                                ScheduleText.key(block.name),
                        onTap: done ? null : onChooseTag,
                      ),
                      Text(
                        minutes == null
                            ? '⚠️ không ghi thời lượng'
                            : minutesText(minutes),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: c.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (!done && split != null && options != null)
              PopupMenuButton<SplitOption>(
                tooltip: 'Chia cycle cho ${block.name}',
                initialValue: split,
                onSelected: onChoose,
                color: c.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                itemBuilder: (context) => [
                  for (final o in options)
                    PopupMenuItem(
                      value: o,
                      child: Text(
                        '${o.recommended ? '⭐ ' : ''}${o.detail}',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        split.label,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: c.textPrimary,
                        ),
                      ),
                      Icon(
                        Icons.unfold_more_rounded,
                        size: 18,
                        color: c.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip({required this.tag, required this.onTap, this.named = true});

  final PomoTask? tag;
  final VoidCallback? onTap;

  /// Shows the tag's name (not when the block already says it).
  final bool named;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final tag = this.tag;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (tag != null)
              CircleAvatar(radius: 5, backgroundColor: Color(tag.colorValue))
            else
              const Icon(
                Icons.warning_amber_rounded,
                size: 14,
                color: PomoTokens.gold,
              ),
            if (named) ...[
              const SizedBox(width: 5),
              Text(
                tag?.name ?? 'Chọn tag',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: c.textPrimary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
