import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../domain/task.dart';
import '../../domain/timer_engine.dart';
import '../../theme/pomo_theme.dart';
import 'task_editor_screen.dart';

/// Bottom sheet: pick the task for the next focus, edit one, or add one.
Future<void> showTaskPicker(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: context.pomo.bgBottom,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (context) => const _TaskPickerSheet(),
  );
}

/// "25 phút × 4 cycle", "Thi thử · 120 phút".
String taskSummary(PomoTask task) {
  if (task.examMode) return 'Thi thử · ${task.focusMinutes} phút';
  if (task.cycles == 1) return '${task.focusMinutes} phút';
  return '${task.focusMinutes} phút × ${task.cycles} cycle';
}

class _TaskPickerSheet extends StatelessWidget {
  const _TaskPickerSheet();

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final c = context.pomo;
    return ListenableBuilder(
      listenable: Listenable.merge([services.tasks, services.timer]),
      builder: (context, _) {
        final tasks = services.tasks.tasks;
        final timer = services.timer;
        final selectedId = timer.task.id;
        final idle = timer.state.phase == TimerPhase.idle;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Chọn task',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        final created = await openTaskEditor(context);
                        if (created != null && context.mounted) {
                          if (idle) timer.selectTask(created);
                          Navigator.of(context).pop();
                        }
                      },
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Task mới'),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 16),
                  children: [
                    for (final task in tasks)
                      ListTile(
                        key: ValueKey('task-${task.id}'),
                        contentPadding: const EdgeInsets.only(
                          left: 24,
                          right: 8,
                        ),
                        leading: CircleAvatar(
                          radius: 9,
                          backgroundColor: Color(task.colorValue),
                        ),
                        title: Text(
                          task.name,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: c.textPrimary,
                          ),
                        ),
                        subtitle: Text(taskSummary(task)),
                        selected: task.id == selectedId,
                        selectedTileColor: c.pill.withValues(alpha: 0.6),
                        onTap: () {
                          if (idle) timer.selectTask(task);
                          Navigator.of(context).pop();
                        },
                        trailing: IconButton(
                          tooltip: 'Sửa ${task.name}',
                          icon: const Icon(Icons.edit_rounded),
                          color: c.textSecondary,
                          onPressed: () => openTaskEditor(context, task: task),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
