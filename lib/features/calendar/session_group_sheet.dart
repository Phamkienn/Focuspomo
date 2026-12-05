import 'package:material_ui/material_ui.dart';

import '../../core/formats.dart';
import '../../domain/focus_session.dart';
import '../../theme/pomo_theme.dart';
import '../../widgets/grouped.dart';
import '../summary/tomato_grid.dart';
import 'day_layout.dart';
import 'session_sheet.dart';

/// The sessions of one block in the calendar. Picking one opens it to
/// change or delete.
Future<void> showSessionGroupSheet(
  BuildContext context,
  SessionGroup group,
) async {
  final picked = await showModalBottomSheet<FocusSession>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: context.pomo.grouped,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (context) => SessionGroupSheet(group: group),
  );
  if (picked != null && context.mounted) {
    await showSessionSheet(context, session: picked);
  }
}

class SessionGroupSheet extends StatelessWidget {
  const SessionGroupSheet({super.key, required this.group});

  final SessionGroup group;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final g = group;
    final range =
        '${hourMinute(g.start.toLocal())} – ${hourMinute(g.end.toLocal())}';
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
              child: Row(
                children: [
                  Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: Color(g.taskColor),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      g.taskName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: c.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 0),
              child: Text(
                '$range · ${g.sessions.length} phiên · '
                'tập trung ${durationLong(g.focusedSeconds)}',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: c.textSecondary,
                ),
              ),
            ),
            const GroupTitle('Chọn một phiên để sửa hoặc xoá'),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 20),
                child: GroupCard(
                  children: [
                    for (final s in g.sessions) _SessionRow(session: s),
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

class _SessionRow extends StatelessWidget {
  const _SessionRow({required this.session});

  final FocusSession session;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final s = session;
    final stopped = s.result == SessionResult.stopped;
    final notes = [
      if (stopped) 'Dừng sớm',
      ?pausesNote(s.pauses, s.pausedSeconds),
    ];
    return GroupRow(
      leading: TomatoIcon(sad: stopped, size: 26),
      title:
          '${hourMinute(s.start.toLocal())} – ${hourMinute(s.end.toLocal())}',
      subtitle: notes.isEmpty ? null : notes.join(' · '),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            durationLong(s.focusedSeconds),
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: c.textSecondary,
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: c.textSecondary),
        ],
      ),
      onTap: () => Navigator.of(context).pop(s),
    );
  }
}
