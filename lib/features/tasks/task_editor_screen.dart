import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../domain/cycle_planner.dart';
import '../../domain/task.dart';
import '../../domain/timer_engine.dart';
import '../../theme/pomo_theme.dart';
import '../../theme/tokens.dart';
import '../timer/clock_text.dart';

/// Opens the editor for [task], or for a new task. Returns the saved task.
Future<PomoTask?> openTaskEditor(BuildContext context, {PomoTask? task}) {
  return Navigator.of(context).push<PomoTask>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => TaskEditorScreen(task: task),
    ),
  );
}

/// Focus minutes, breaks, the number of cycles and split suggestions.
class TaskEditorScreen extends StatefulWidget {
  const TaskEditorScreen({super.key, this.task});

  /// Null for a new task.
  final PomoTask? task;

  @override
  State<TaskEditorScreen> createState() => _TaskEditorScreenState();
}

class _TaskEditorScreenState extends State<TaskEditorScreen> {
  late PomoTask _draft;
  late final TextEditingController _name;
  final _total = TextEditingController();
  String? _nameError;

  bool get _isNew => widget.task == null;

  @override
  void initState() {
    super.initState();
    _draft =
        widget.task ??
        PomoTask(id: '', name: '', colorValue: _nextColor().toARGB32());
    _name = TextEditingController(text: _draft.name);
  }

  Color _nextColor() {
    final used = {
      for (final t in AppScope.of(context).tasks.tasks) t.colorValue,
    };
    return PomoTokens.tagPalette.firstWhere(
      (color) => !used.contains(color.toARGB32()),
      orElse: () => PomoTokens.tagPalette.first,
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _total.dispose();
    super.dispose();
  }

  void _set(PomoTask next) => setState(() => _draft = next);

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = 'Đặt tên cho task');
      return;
    }
    final services = AppScope.of(context);
    final tasks = services.tasks;
    var draft = _draft.copyWith(name: name);
    final old = widget.task;
    // Strict blocking began while the editor was open: keep it on.
    if (old != null &&
        services.blocker.strictNow &&
        services.timer.task.id == old.id) {
      draft = draft.copyWith(blockApps: old.blockApps);
    }
    final PomoTask saved;
    if (_isNew) {
      saved = tasks.create(draft);
    } else {
      saved = draft.normalized();
      tasks.save(saved);
    }
    Navigator.of(context).pop(saved);
  }

  Future<void> _delete() async {
    final services = AppScope.of(context);
    final task = widget.task!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Xoá task “${task.name}”?'),
        content: const Text(
          'Các phiên đã tập trung vẫn được giữ trong lịch sử.',
        ),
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
    services.tasks.archive(task.id);
    Navigator.of(context).pop();
  }

  /// Planned time from the first start to the end of the last cycle.
  int _wallMinutes(PomoTask t) {
    var minutes = t.totalFocusMinutes;
    if (t.examMode) return minutes;
    for (var cycle = 1; cycle < t.cycles; cycle++) {
      final long = cycle % t.longBreakAfter == 0 && t.longBreakMinutes > 0;
      minutes += long ? t.longBreakMinutes : t.shortBreakMinutes;
    }
    return minutes;
  }

  (int, int)? _parseTotal() {
    final match = RegExp(
      r'^\s*(\d{1,3})\s*(?:[-–]\s*(\d{1,3}))?\s*(?:p|ph|phút|m)?\s*$',
    ).firstMatch(_total.text);
    if (match == null) return null;
    final lo = int.parse(match.group(1)!);
    final hi = int.tryParse(match.group(2) ?? '') ?? lo;
    if (lo < 5 && hi < 5) return null;
    return (lo, hi);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final services = AppScope.of(context);
    final t = _draft;
    final runningThis =
        !_isNew &&
        services.timer.state.phase != TimerPhase.idle &&
        services.timer.task.id == t.id;
    final canDelete =
        !_isNew && services.tasks.tasks.length > 1 && !runningThis;
    final lockedBlocking = runningThis && services.blocker.strictNow;

    return Scaffold(
      backgroundColor: c.bgBottom,
      appBar: AppBar(
        backgroundColor: c.bgBottom,
        foregroundColor: c.textPrimary,
        leading: IconButton(
          tooltip: 'Đóng',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          _isNew ? 'Task mới' : 'Sửa task',
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(onPressed: _save, child: const Text('Lưu')),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              if (runningThis)
                const _Note('Task đang chạy: thay đổi áp dụng từ cycle sau.'),
              TextField(
                controller: _name,
                autofocus: _isNew,
                maxLength: 40,
                textCapitalization: TextCapitalization.sentences,
                inputFormatters: [
                  FilteringTextInputFormatter.deny(RegExp(r'[\n\r\t]')),
                ],
                decoration: InputDecoration(
                  labelText: 'Tên task',
                  hintText: 'VD: Đọc sách, TOEIC Listening',
                  errorText: _nameError,
                ),
                onChanged: (_) {
                  if (_nameError != null) setState(() => _nameError = null);
                },
              ),
              const SizedBox(height: 8),
              _ColorRow(
                selected: t.colorValue,
                onSelected: (value) => _set(t.copyWith(colorValue: value)),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Chế độ thi thử'),
                subtitle: const Text(
                  'Một cycle dài, không chia nhỏ, không nghỉ',
                ),
                value: t.examMode,
                onChanged: (value) => _set(t.copyWith(examMode: value)),
              ),
              if (services.blocker.supported)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Chặn app khi tập trung'),
                  subtitle: Text(
                    lockedBlocking
                        ? 'Đang chặn nghiêm ngặt · đổi sau khi hết phiên'
                        : 'Dùng danh sách chặn trong Cài đặt',
                  ),
                  value: t.blockApps,
                  // Strict blocking cannot be undone through the task.
                  onChanged: lockedBlocking
                      ? null
                      : (value) => _set(t.copyWith(blockApps: value)),
                ),
              _StepperRow(
                label: 'Mỗi cycle',
                value: t.focusMinutes,
                min: PomoTask.minFocus,
                max: PomoTask.maxFocus,
                step: 5,
                unit: 'phút',
                onChanged: (v) => _set(t.copyWith(focusMinutes: v)),
              ),
              if (!t.examMode) ...[
                _StepperRow(
                  label: 'Số cycle',
                  value: t.cycles,
                  min: PomoTask.minCycles,
                  max: PomoTask.maxCycles,
                  unit: 'cycle',
                  onChanged: (v) => _set(t.copyWith(cycles: v)),
                ),
                _StepperRow(
                  label: 'Nghỉ ngắn',
                  value: t.shortBreakMinutes,
                  min: 0,
                  max: PomoTask.maxShortBreak,
                  unit: 'phút',
                  zeroLabel: 'Không nghỉ',
                  onChanged: (v) => _set(t.copyWith(shortBreakMinutes: v)),
                ),
                _StepperRow(
                  label: 'Nghỉ dài',
                  value: t.longBreakMinutes,
                  min: 0,
                  max: PomoTask.maxLongBreak,
                  step: 5,
                  unit: 'phút',
                  zeroLabel: 'Không nghỉ',
                  onChanged: (v) => _set(t.copyWith(longBreakMinutes: v)),
                ),
                _StepperRow(
                  label: 'Nghỉ dài sau mỗi',
                  value: t.longBreakAfter,
                  min: PomoTask.minLongBreakAfter,
                  max: PomoTask.maxLongBreakAfter,
                  unit: 'cycle',
                  onChanged: (v) => _set(t.copyWith(longBreakAfter: v)),
                ),
              ],
              const SizedBox(height: 8),
              _Note(
                t.examMode || t.cycles == 1
                    ? 'Tổng: ${formatMinutes(t.totalFocusMinutes * 60)} tập trung'
                    : 'Tổng: ${t.cycles} × ${t.focusMinutes} phút = '
                          '${formatMinutes(t.totalFocusMinutes * 60)} tập trung'
                          ' · cả nghỉ ≈ ${formatMinutes(_wallMinutes(t) * 60)}',
                key: const ValueKey('task-total'),
              ),
              const SizedBox(height: 24),
              _SplitHelper(
                controller: _total,
                parse: _parseTotal,
                task: t,
                onChanged: () => setState(() {}),
                onApply: (option) => _set(
                  t.copyWith(
                    focusMinutes: option.focusMinutes,
                    cycles: option.cycles,
                  ),
                ),
              ),
              if (!_isNew) ...[
                const SizedBox(height: 32),
                OutlinedButton.icon(
                  onPressed: canDelete ? _delete : null,
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('Xoá task'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// "How long is this block?" → split suggestions, best first.
class _SplitHelper extends StatelessWidget {
  const _SplitHelper({
    required this.controller,
    required this.parse,
    required this.task,
    required this.onChanged,
    required this.onApply,
  });

  final TextEditingController controller;
  final (int, int)? Function() parse;
  final PomoTask task;
  final VoidCallback onChanged;
  final ValueChanged<SplitOption> onApply;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final range = parse();
    final suggestions = range == null
        ? const <SplitOption>[]
        : CyclePlanner.suggest(
            minMinutes: range.$1,
            maxMinutes: range.$2,
            shortBreak: task.shortBreakMinutes,
            examMode: task.examMode,
          );
    final suggested = {for (final o in suggestions) o.label};
    final even = range == null || task.examMode
        ? const <SplitOption>[]
        : [
            for (var n = 2; n <= 4; n++)
              if (range.$2 ~/ n >= PomoTask.minFocus)
                CyclePlanner.splitEvenly(
                  totalMinutes: range.$2,
                  cycles: n,
                  shortBreak: task.shortBreakMinutes,
                ),
          ].where((o) => !suggested.contains(o.label)).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Gợi ý chia cycle',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w900,
            color: c.textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Nhập thời gian dự định học (một số hoặc khoảng), ví dụ 30 hoặc 30-40.',
          style: TextStyle(color: c.textSecondary),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const ValueKey('split-total'),
          controller: controller,
          keyboardType: TextInputType.text,
          inputFormatters: [LengthLimitingTextInputFormatter(12)],
          decoration: const InputDecoration(
            labelText: 'Tổng thời gian (phút)',
            hintText: '30-40',
          ),
          onChanged: (_) => onChanged(),
        ),
        if (suggestions.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in suggestions)
                ActionChip(
                  key: ValueKey('split-${option.label}'),
                  avatar: option.recommended
                      ? const Icon(
                          Icons.star_rounded,
                          color: PomoTokens.tomatoSad,
                        )
                      : null,
                  label: Text(option.detail),
                  onPressed: () => onApply(option),
                ),
            ],
          ),
        ],
        if (even.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'Hoặc chia đều ${range!.$2} phút thành:',
            style: TextStyle(color: c.textSecondary),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in even)
                ActionChip(
                  key: ValueKey('even-${option.cycles}'),
                  label: Text(option.detail),
                  onPressed: () => onApply(option),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _ColorRow extends StatelessWidget {
  const _ColorRow({required this.selected, required this.onSelected});

  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final (i, color) in PomoTokens.tagPalette.indexed)
          Semantics(
            label: 'Màu ${i + 1}',
            selected: color.toARGB32() == selected,
            button: true,
            child: InkResponse(
              onTap: () => onSelected(color.toARGB32()),
              radius: 22,
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                child: color.toARGB32() == selected
                    ? const Icon(
                        Icons.check_rounded,
                        color: Colors.white,
                        size: 20,
                      )
                    : null,
              ),
            ),
          ),
      ],
    );
  }
}

class _StepperRow extends StatelessWidget {
  const _StepperRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.unit,
    required this.onChanged,
    this.step = 1,
    this.zeroLabel,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final int step;
  final String unit;
  final String? zeroLabel;
  final ValueChanged<int> onChanged;

  int get _down =>
      (value % step == 0 ? value - step : value - value % step).clamp(min, max);

  int get _up => (value + step - value % step).clamp(min, max);

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final text = value == 0 && zeroLabel != null ? zeroLabel! : '$value $unit';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: c.textPrimary,
              ),
            ),
          ),
          IconButton.filledTonal(
            tooltip: 'Giảm $label',
            onPressed: value > min ? () => onChanged(_down) : null,
            icon: const Icon(Icons.remove_rounded),
          ),
          SizedBox(
            width: 104,
            child: Text(
              text,
              key: ValueKey('value-$label'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: c.textPrimary,
              ),
            ),
          ),
          IconButton.filledTonal(
            tooltip: 'Tăng $label',
            onPressed: value < max ? () => onChanged(_up) : null,
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: c.pill.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        text,
        style: TextStyle(fontWeight: FontWeight.w700, color: c.textPrimary),
      ),
    );
  }
}
