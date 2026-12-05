import 'package:sqlite3/sqlite3.dart';

import '../core/clock.dart';
import '../domain/focus_session.dart';
import 'pomo_database.dart';

/// A session changed on this device and not yet in the Focus Log.
typedef UnsentSession = ({
  FocusSession session,
  bool deleted,
  String? logPage,
  int updatedAt,
});

/// Focus sessions (the history behind statistics and the calendar).
///
/// Every change made here marks the session "dirty" until the Focus Log
/// sync (Phase 4) has sent it; changes that came from the Focus Log do
/// not.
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
  dirty = 1, updated_at = ?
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
  planned_seconds = ?, focused_seconds = ?, result = ?, dirty = 1,
  updated_at = ?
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
      'UPDATE sessions SET deleted = 1, dirty = 1, updated_at = ? '
      'WHERE id = ?',
      [_clock.now().millisecondsSinceEpoch, id],
    );
  }

  // Focus Log ---------------------------------------------------------------

  /// Sessions changed here and not sent yet, deleted ones too, oldest
  /// change first.
  List<UnsentSession> unsent({int limit = 50}) {
    final rows = _db.raw.select(
      'SELECT * FROM sessions WHERE dirty = 1 ORDER BY updated_at LIMIT ?',
      [limit],
    );
    return [
      for (final row in rows)
        (
          session: _fromRow(row),
          deleted: row['deleted'] == 1,
          logPage: row['log_page'] as String?,
          updatedAt: row['updated_at'] as int,
        ),
    ];
  }

  int unsentCount() =>
      _db.raw
              .select('SELECT count(*) AS n FROM sessions WHERE dirty = 1')
              .first['n']
          as int;

  /// [id] is in the Focus Log as row [logPage]; not when it changed again
  /// after it was read ([updatedAt]): then it is sent again.
  void markSent(String id, {required String? logPage, required int updatedAt}) {
    _db.raw.execute(
      '''
UPDATE sessions SET dirty = 0, log_page = coalesce(?, log_page)
WHERE id = ? AND updated_at = ?
''',
      [logPage, id, updatedAt],
    );
  }

  /// Applies a Focus Log row (from this device or another). A change made
  /// here and not sent yet wins. [same] tells whether the row holds what is
  /// here already (by default: equal but for the task id). Returns whether
  /// anything changed.
  bool applyRemote(
    FocusSession s, {
    required bool deleted,
    required String logPage,
    bool Function(FocusSession local, FocusSession remote)? same,
  }) {
    final rows = _db.raw.select('SELECT * FROM sessions WHERE id = ?', [s.id]);
    final now = _clock.now().millisecondsSinceEpoch;
    if (rows.isEmpty) {
      if (deleted) return false;
      _db.raw.execute(
        '''
INSERT INTO sessions (id, task_id, task_name, task_color, start_ms, end_ms,
  planned_seconds, focused_seconds, result, cycle, total_cycles, device,
  pauses, paused_seconds, created_at, updated_at, dirty, log_page)
VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?)
''',
        [..._values(s), now, now, logPage],
      );
      return true;
    }
    final row = rows.first;
    if (row['dirty'] == 1) return false;
    final wasDeleted = row['deleted'] == 1;
    if (deleted) {
      if (wasDeleted) return false;
      _db.raw.execute(
        'UPDATE sessions SET deleted = 1, log_page = ?, updated_at = ? '
        'WHERE id = ?',
        [logPage, now, s.id],
      );
      return true;
    }
    // The task id is this device's own: only the rest is compared.
    final local = _fromRow(row);
    final unchanged =
        same?.call(local, s) ?? local == s.copyWithTaskId(local.taskId);
    if (!wasDeleted && unchanged) {
      if (row['log_page'] != logPage) {
        _db.raw.execute('UPDATE sessions SET log_page = ? WHERE id = ?', [
          logPage,
          s.id,
        ]);
      }
      return false;
    }
    _db.raw.execute(
      '''
UPDATE sessions
SET task_id = ?, task_name = ?, task_color = ?, start_ms = ?, end_ms = ?,
  planned_seconds = ?, focused_seconds = ?, result = ?, cycle = ?,
  total_cycles = ?, device = ?, pauses = ?, paused_seconds = ?, deleted = 0,
  log_page = ?, updated_at = ?
WHERE id = ?
''',
      [s.taskId ?? local.taskId, ..._values(s).skip(2), logPage, now, s.id],
    );
    return true;
  }

  /// id, task id, then the columns of [s] in table order (up to
  /// paused_seconds).
  static List<Object?> _values(FocusSession s) => [
    s.id,
    s.taskId,
    s.taskName,
    s.taskColor,
    s.start.millisecondsSinceEpoch,
    s.end.millisecondsSinceEpoch,
    s.plannedSeconds,
    s.focusedSeconds,
    s.result.name,
    s.cycle,
    s.totalCycles,
    s.device,
    s.pauses,
    s.pausedSeconds,
  ];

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
