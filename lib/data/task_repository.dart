import 'package:sqlite3/sqlite3.dart';

import '../core/clock.dart';
import '../core/ids.dart';
import '../domain/task.dart';
import 'pomo_database.dart';

/// Tasks stored on this device.
class TaskRepository {
  TaskRepository(this._db, this._clock);

  final PomoDatabase _db;
  final Clock _clock;

  /// Tasks shown in the picker, in the user's order.
  List<PomoTask> all() {
    final rows = _db.raw.select(
      'SELECT * FROM tasks WHERE archived = 0 ORDER BY sort_order, created_at',
    );
    return [for (final row in rows) _fromRow(row)];
  }

  /// Also finds archived tasks (old sessions and a saved timer may use them).
  PomoTask? byId(String id) {
    final rows = _db.raw.select('SELECT * FROM tasks WHERE id = ?', [id]);
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  /// A new task, placed last.
  PomoTask create(PomoTask draft) {
    final task = PomoTask(
      id: randomHex(),
      name: draft.name,
      colorValue: draft.colorValue,
      focusMinutes: draft.focusMinutes,
      cycles: draft.cycles,
      shortBreakMinutes: draft.shortBreakMinutes,
      longBreakMinutes: draft.longBreakMinutes,
      longBreakAfter: draft.longBreakAfter,
      examMode: draft.examMode,
      blockApps: draft.blockApps,
      sortOrder: _nextSortOrder(),
    ).normalized();
    save(task);
    return task;
  }

  /// Inserts or updates [task] (values are clamped to their allowed range).
  void save(PomoTask task) {
    final t = task.normalized();
    final now = _clock.now().millisecondsSinceEpoch;
    _db.raw.execute(
      '''
INSERT INTO tasks (id, name, color, focus_minutes, cycles,
  short_break_minutes, long_break_minutes, long_break_after, exam_mode,
  block_apps, sort_order, archived, created_at, updated_at)
VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?, ?)
ON CONFLICT (id) DO UPDATE SET
  name = excluded.name,
  color = excluded.color,
  focus_minutes = excluded.focus_minutes,
  cycles = excluded.cycles,
  short_break_minutes = excluded.short_break_minutes,
  long_break_minutes = excluded.long_break_minutes,
  long_break_after = excluded.long_break_after,
  exam_mode = excluded.exam_mode,
  block_apps = excluded.block_apps,
  sort_order = excluded.sort_order,
  archived = 0,
  updated_at = excluded.updated_at
''',
      [
        t.id,
        t.name,
        t.colorValue,
        t.focusMinutes,
        t.cycles,
        t.shortBreakMinutes,
        t.longBreakMinutes,
        t.longBreakAfter,
        t.examMode ? 1 : 0,
        t.blockApps ? 1 : 0,
        t.sortOrder,
        now,
        now,
      ],
    );
  }

  /// Hides the task; its sessions keep their name and color.
  void archive(String id) {
    _db.raw.execute(
      'UPDATE tasks SET archived = 1, updated_at = ? WHERE id = ?',
      [_clock.now().millisecondsSinceEpoch, id],
    );
  }

  /// Saves the order of the picker list.
  void reorder(List<String> ids) {
    final now = _clock.now().millisecondsSinceEpoch;
    _db.transaction(() {
      for (var i = 0; i < ids.length; i++) {
        _db.raw.execute(
          'UPDATE tasks SET sort_order = ?, updated_at = ? WHERE id = ?',
          [i, now, ids[i]],
        );
      }
    });
  }

  /// First start: two example tasks.
  void seedIfEmpty() {
    final count = _db.raw.select('SELECT count(*) AS n FROM tasks').first['n'];
    if (count != 0) return;
    _db.transaction(() {
      create(const PomoTask(id: '', name: 'Học tập', colorValue: 0xFF029E4D));
      create(
        const PomoTask(
          id: '',
          name: 'Đọc',
          colorValue: 0xFF3D8BFF,
          focusMinutes: 15,
          cycles: 2,
        ),
      );
    });
  }

  int _nextSortOrder() {
    final row = _db.raw
        .select('SELECT coalesce(max(sort_order), -1) + 1 AS n FROM tasks')
        .first;
    return row['n'] as int;
  }

  static PomoTask _fromRow(Row row) => PomoTask(
    id: row['id'] as String,
    name: row['name'] as String,
    colorValue: row['color'] as int,
    focusMinutes: row['focus_minutes'] as int,
    cycles: row['cycles'] as int,
    shortBreakMinutes: row['short_break_minutes'] as int,
    longBreakMinutes: row['long_break_minutes'] as int,
    longBreakAfter: row['long_break_after'] as int,
    examMode: row['exam_mode'] == 1,
    blockApps: row['block_apps'] == 1,
    sortOrder: row['sort_order'] as int,
  );
}
