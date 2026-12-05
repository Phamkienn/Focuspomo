import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../core/dates.dart';
import '../../core/formats.dart';
import '../../core/ids.dart';
import '../../domain/focus_session.dart';
import '../../theme/pomo_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/grouped.dart';
import '../../widgets/pill_segments.dart';
import '../../widgets/time_wheel.dart';

/// Adds a session by hand ([session] null, on [day]), or edits or deletes
/// [session].
Future<void> showSessionSheet(
  BuildContext context, {
  FocusSession? session,
  DateTime? day,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: context.pomo.grouped,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (context) => SessionSheet(session: session, day: day),
  );
}

class SessionSheet extends StatefulWidget {
  const SessionSheet({super.key, this.session, this.day});

  final FocusSession? session;

  /// The day on screen in the calendar: where a new session goes.
  final DateTime? day;

  /// Longest session that can be entered by hand.
  static const maxMinutes = 12 * 60;

  @override
  State<SessionSheet> createState() => _SessionSheetState();
}

class _SessionSheetState extends State<SessionSheet> {
  late final AppServices _services = AppScope.of(context);

  late String? _taskId;
  late String _taskName;
  late int _taskColor;

  /// Local time.
  late DateTime _start;
  late int _seconds;
  late SessionResult _result;

  /// Times stay exactly as recorded unless the user changes them.
  bool _timesEdited = false;
  bool _wheelOpen = false;

  FocusSession? get _original => widget.session;
  bool get _isNew => _original == null;

  @override
  void initState() {
    super.initState();
    final s = _original;
    if (s != null) {
      _taskId = s.taskId;
      _taskName = s.taskName;
      _taskColor = s.taskColor;
      _start = s.start.toLocal();
      _seconds = s.focusedSeconds;
      _result = s.result;
      return;
    }
    final task = _services.timer.task;
    _taskId = task.id;
    _taskName = task.name;
    _taskColor = task.colorValue;
    _seconds = task.focusMinutes * 60;
    _result = SessionResult.completed;
    final now = _services.clock.now().toLocal();
    final day = widget.day ?? startOfDay(now);
    if (isSameDay(day, now) || day.isAfter(now)) {
      // Just finished: ends at the last five-minute mark.
      final end = DateTime(
        now.year,
        now.month,
        now.day,
        now.hour,
        now.minute - now.minute % 5,
      );
      _start = end.subtract(Duration(seconds: _seconds));
    } else {
      _start = DateTime(day.year, day.month, day.day, 9);
    }
  }

  DateTime get _end => _timesEdited || _isNew
      ? _start.add(Duration(seconds: _seconds))
      : _original!.end.toLocal();

  String? get _problem {
    final now = _services.clock.now().toLocal();
    if (_end.isAfter(now.add(const Duration(minutes: 1)))) {
      return 'Phiên này kết thúc ở tương lai. Lùi giờ bắt đầu lại nhé.';
    }
    return null;
  }

  void _editTimes(VoidCallback change) => setState(() {
    _timesEdited = true;
    change();
  });

  void _moveDay(int days) => _editTimes(() {
    final d = addDays(_start, days);
    _start = DateTime(
      d.year,
      d.month,
      d.day,
      _start.hour,
      _start.minute,
      _start.second,
    );
  });

  void _step(int direction) => _editTimes(() {
    final minutes = (_seconds / 60).round();
    final target = direction < 0
        ? math.max(5, ((minutes - 1) ~/ 5) * 5)
        : math.min(SessionSheet.maxMinutes, (minutes ~/ 5 + 1) * 5);
    _seconds = target * 60;
  });

  void _save() {
    final original = _original;
    final keep = original != null && !_timesEdited;
    final start = keep ? original.start : _start.toUtc();
    final end = keep ? original.end : _end.toUtc();
    final focused = keep ? original.focusedSeconds : _seconds;
    final session = FocusSession(
      id: original?.id ?? randomHex(),
      taskId: _taskId,
      taskName: _taskName,
      taskColor: _taskColor,
      start: start,
      end: end,
      plannedSeconds: original?.plannedSeconds ?? focused,
      focusedSeconds: focused,
      result: _result,
      cycle: original?.cycle ?? 1,
      totalCycles: original?.totalCycles ?? 1,
      device: original?.device ?? _services.device,
    );
    if (original == null) {
      _services.sessions.add(session);
    } else {
      _services.sessions.update(session);
    }
    _services.timer.sessionsVersion.value++;
    Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xoá phiên này?'),
        content: const Text('Quả cà chua của phiên này cũng rời khỏi đống.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Huỷ'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xoá'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    _services.sessions.delete(_original!.id);
    _services.timer.sessionsVersion.value++;
    Navigator.of(context).pop();
  }

  String _dayLabel(DateTime day, DateTime today) {
    if (isSameDay(day, today)) return 'Hôm nay';
    if (isSameDay(day, addDays(today, -1))) return 'Hôm qua';
    return '${weekdayShort(day)}, ${dayMonth(day)}';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final today = startOfDay(_services.clock.now().toLocal());
    final end = _end;
    final problem = _problem;
    final endsNextDay = !isSameDay(end, _start);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                _isNew ? 'Thêm phiên' : 'Sửa phiên',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  color: c.textPrimary,
                ),
              ),
            ),
            const GroupTitle('Task'),
            GroupCard(
              padding: const EdgeInsets.all(12),
              children: [
                Wrap(spacing: 8, runSpacing: 8, children: _taskChips()),
              ],
            ),
            const GroupTitle('Thời gian'),
            GroupCard(
              children: [
                GroupRow(
                  title: 'Ngày',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Ngày trước',
                        icon: const Icon(Icons.chevron_left_rounded),
                        color: c.textPrimary,
                        onPressed: () => _moveDay(-1),
                      ),
                      SizedBox(
                        width: 86,
                        child: Text(
                          _dayLabel(_start, today),
                          textAlign: TextAlign.center,
                          style: _valueStyle(c),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Ngày sau',
                        icon: const Icon(Icons.chevron_right_rounded),
                        color: c.textPrimary,
                        onPressed: startOfDay(_start).isBefore(today)
                            ? () => _moveDay(1)
                            : null,
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    GroupRow(
                      title: 'Bắt đầu',
                      onTap: () => setState(() => _wheelOpen = !_wheelOpen),
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        decoration: ShapeDecoration(
                          color: c.textSecondary.withValues(
                            alpha: _wheelOpen ? 0.2 : 0.1,
                          ),
                          shape: const StadiumBorder(),
                        ),
                        child: Text(hourMinute(_start), style: _valueStyle(c)),
                      ),
                    ),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child: _wheelOpen
                          ? Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: TimeWheel(
                                hour: _start.hour,
                                minute: _start.minute,
                                onChanged: (h, m) => _editTimes(() {
                                  _start = DateTime(
                                    _start.year,
                                    _start.month,
                                    _start.day,
                                    h,
                                    m,
                                  );
                                }),
                              ),
                            )
                          : const SizedBox(width: double.infinity),
                    ),
                  ],
                ),
                GroupRow(
                  title: 'Tập trung',
                  subtitle: _original == null
                      ? null
                      : pausesNote(_original!.pauses, _original!.pausedSeconds),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Bớt 5 phút',
                        icon: const Icon(Icons.remove_rounded),
                        color: c.textPrimary,
                        onPressed: _seconds > 5 * 60 ? () => _step(-1) : null,
                      ),
                      SizedBox(
                        width: 96,
                        child: Text(
                          durationLong(_seconds),
                          textAlign: TextAlign.center,
                          style: _valueStyle(c),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Thêm 5 phút',
                        icon: const Icon(Icons.add_rounded),
                        color: c.textPrimary,
                        onPressed: _seconds < SessionSheet.maxMinutes * 60
                            ? () => _step(1)
                            : null,
                      ),
                    ],
                  ),
                ),
                GroupRow(
                  title: 'Kết thúc',
                  trailing: Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Text(
                      endsNextDay
                          ? '${hourMinute(end)} hôm sau'
                          : hourMinute(end),
                      style: _valueStyle(c).copyWith(color: c.textSecondary),
                    ),
                  ),
                ),
              ],
            ),
            const GroupTitle('Kết quả'),
            GroupCard(
              padding: const EdgeInsets.all(10),
              children: [
                PillSegments<SessionResult>(
                  expanded: true,
                  segments: const {
                    SessionResult.completed: 'Hoàn thành',
                    SessionResult.stopped: 'Dừng sớm',
                  },
                  selected: _result,
                  onChanged: (r) => setState(() => _result = r),
                ),
              ],
            ),
            if (problem != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
                child: Text(
                  problem,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: PomoTokens.today,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 22, 16, 4),
              child: Row(
                children: [
                  if (!_isNew) ...[
                    Expanded(
                      child: _SheetButton(
                        label: 'Xoá',
                        background: PomoTokens.today.withValues(alpha: 0.12),
                        foreground: PomoTokens.today,
                        onPressed: _delete,
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    flex: 2,
                    child: _SheetButton(
                      label: _isNew ? 'Thêm phiên' : 'Lưu',
                      background: c.buttonPrimary,
                      foreground: c.onButtonPrimary,
                      onPressed: problem == null ? _save : null,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  TextStyle _valueStyle(PomoColors c) => TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w800,
    color: c.textPrimary,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  List<Widget> _taskChips() {
    final tasks = _services.tasks.tasks;
    final chips = <Widget>[];
    // A session of a deleted task keeps that task's name and color.
    if (!tasks.any((t) => t.id == _taskId)) {
      chips.add(
        _TaskChip(
          name: _taskName,
          color: Color(_taskColor),
          selected: true,
          onTap: () {},
        ),
      );
    }
    for (final t in tasks) {
      chips.add(
        _TaskChip(
          name: t.name,
          color: Color(t.colorValue),
          selected: t.id == _taskId,
          onTap: () => setState(() {
            _taskId = t.id;
            _taskName = t.name;
            _taskColor = t.colorValue;
          }),
        ),
      );
    }
    return chips;
  }
}

class _TaskChip extends StatelessWidget {
  const _TaskChip({
    required this.name,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final ink = color.computeLuminance() > 0.36
        ? PomoTokens.textFace
        : const Color(0xFFFFFFFF);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? color : c.textSecondary.withValues(alpha: 0.1),
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (selected)
                  Icon(Icons.check_rounded, size: 18, color: ink)
                else
                  Container(
                    width: 12,
                    height: 12,
                    margin: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                const SizedBox(width: 6),
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: selected ? ink : c.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SheetButton extends StatelessWidget {
  const _SheetButton({
    required this.label,
    required this.background,
    required this.foreground,
    required this.onPressed,
  });

  final String label;
  final Color background;
  final Color foreground;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        minimumSize: const Size.fromHeight(54),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(
          fontFamily: PomoTheme.fontFamily,
          fontSize: 17,
          fontWeight: FontWeight.w800,
        ),
      ),
      child: Text(label),
    );
  }
}
