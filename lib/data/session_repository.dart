import 'package:sqlite3/sqlite3.dart';

import '../core/clock.dart';
import '../domain/focus_session.dart';
import 'pomo_database.dart';

/// Focus sessions (the history behind statistics and the calendar).
class SessionRepository {
  SessionRepository(this._db, this._clock);

  final PomoDatabase _db;
  final Clock _clock;

  /// Saves [session]. Saving the same id twice keeps the first copy, so a
  /// timer step replayed after a crash cannot count twice.
  void add(FocusSession session) {
    final now = _clock.now().millisecondsSinceEpoch;
    _db.raw.execute(
      '''
INSERT INTO sessions (id, task_id, task_name, task_color, start_ms, end_ms,
  planned_seconds, focused_seconds, result, cycle, total_cycles, device,
  pauses, paused_seconds, created_at, updated_at)
VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
ON CONFLICT (id) DO NOTHING
''',
      [
        session.id,
        session.taskId,
        session.taskName,
        session.taskColor,
        session.start.millisecondsSinceEpoch,
        session.end.millisecondsSinceEpoch,
        session.plannedSeconds,
        session.focusedSeconds,
        session.result.name,
        session.cycle,
        session.totalCycles,
        session.device,
        session.pauses,
        session.pausedSeconds,
        now,
        now,
      ],
    );
  }

  /// "+5 min": the session got longer. [pauses] and [pausedSeconds] are
  /// the session's totals so far, when known.
  void extend(
    String id, {
    required DateTime newEnd,
    required int addedSeconds,
    int? pauses,
    int? pausedSeconds,
  }) {
    _db.raw.execute(
      '''
UPDATE sessions
SET end_ms = max(end_ms, ?), focused_seconds = focused_seconds + ?,
  pauses = max(pauses, coalesce(?, pauses)),
  paused_seconds = max(paused_seconds, coalesce(?, paused_seconds)),
  updated_at = ?
WHERE id = ?
''',
      [
        newEnd.millisecondsSinceEpoch,
        addedSeconds,
        pauses,
        pausedSeconds,
        _clock.now().millisecondsSinceEpoch,
        id,
      ],
    );
  }

  /// Saves an edit from the calendar: task, times, length and result.
  void update(FocusSession session) {
    _db.raw.execute(
      '''
UPDATE sessions
SET task_id = ?, task_name = ?, task_color = ?, start_ms = ?, end_ms = ?,
  planned_seconds = ?, focused_seconds = ?, result = ?, updated_at = ?
WHERE id = ? AND deleted = 0
''',
      [
        session.taskId,
        session.taskName,
        session.taskColor,
        session.start.millisecondsSinceEpoch,
        session.end.millisecondsSinceEpoch,
        session.plannedSeconds,
        session.focusedSeconds,
        session.result.name,
        _clock.now().millisecondsSinceEpoch,
        session.id,
      ],
    );
  }

  FocusSession? byId(String id) {
    final rows = _db.raw.select(
      'SELECT * FROM sessions WHERE id = ? AND deleted = 0',
      [id],
    );
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  /// Sessions that started in [from, to), oldest first.
  List<FocusSession> between(DateTime from, DateTime to) {
    final rows = _db.raw.select(
      '''
SELECT * FROM sessions
WHERE deleted = 0 AND start_ms >= ? AND start_ms < ?
ORDER BY start_ms
''',
      [from.millisecondsSinceEpoch, to.millisecondsSinceEpoch],
    );
    return [for (final row in rows) _fromRow(row)];
  }

  /// Seconds of focus in sessions that started in [from, to).
  int focusedSecondsBetween(DateTime from, DateTime to) {
    final row = _db.raw
        .select(
          '''
SELECT coalesce(sum(focused_seconds), 0) AS s FROM sessions
WHERE deleted = 0 AND start_ms >= ? AND start_ms < ?
''',
          [from.millisecondsSinceEpoch, to.millisecondsSinceEpoch],
        )
        .first;
    return row['s'] as int;
  }

  /// Finished and stopped sessions and focus time, over all history.
  ({int completed, int stopped, int seconds}) totals() {
    final row = _db.raw.select('''
SELECT coalesce(sum(result = 'completed'), 0) AS c,
  coalesce(sum(result = 'stopped'), 0) AS s,
  coalesce(sum(focused_seconds), 0) AS t
FROM sessions WHERE deleted = 0
''').first;
    return (
      completed: row['c'] as int,
      stopped: row['s'] as int,
      seconds: row['t'] as int,
    );
  }

  /// When each finished session since [from] started (for streaks).
  List<DateTime> completedStartsSince(DateTime from) {
    final rows = _db.raw.select(
      '''
SELECT start_ms FROM sessions
WHERE deleted = 0 AND result = 'completed' AND start_ms >= ?
ORDER BY start_ms
''',
      [from.millisecondsSinceEpoch],
    );
    return [for (final row in rows) _time(row['start_ms'] as int)];
  }

  /// Hides a session (kept as a tombstone for sync later).
  void delete(String id) {
    _db.raw.execute(
      'UPDATE sessions SET deleted = 1, updated_at = ? WHERE id = ?',
      [_clock.now().millisecondsSinceEpoch, id],
    );
  }

  static FocusSession _fromRow(Row row) => FocusSession(
    id: row['id'] as String,
    taskId: row['task_id'] as String?,
    taskName: row['task_name'] as String,
    taskColor: row['task_color'] as int,
    start: _time(row['start_ms'] as int),
    end: _time(row['end_ms'] as int),
    plannedSeconds: row['planned_seconds'] as int,
    focusedSeconds: row['focused_seconds'] as int,
    result: SessionResult.values.byName(row['result'] as String),
    cycle: row['cycle'] as int,
    totalCycles: row['total_cycles'] as int,
    device: row['device'] as String,
    pauses: row['pauses'] as int,
    pausedSeconds: row['paused_seconds'] as int,
  );

  static DateTime _time(int ms) =>
      DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
}
