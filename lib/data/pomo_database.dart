import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import '../core/ids.dart';
import 'key_store.dart';

/// The database file exists, but the key to open it is gone or wrong
/// (for example after the app's secure storage was cleared).
class DatabaseLockedException implements Exception {
  const DatabaseLockedException(this.message);

  final String message;

  @override
  String toString() => 'DatabaseLockedException: $message';
}

/// The app's local database: one encrypted SQLite file
/// (SQLite3MultipleCiphers, ChaCha20-Poly1305).
class PomoDatabase {
  PomoDatabase._(this.raw, this.path);

  final Database raw;
  final String path;

  static const fileName = 'pomo.db';
  static const schemaVersion = 4;

  static final _keyPattern = RegExp(r'^[0-9a-f]{64}$');

  /// Opens the database in [directory], creating the file and its key on
  /// first use. Throws [DatabaseLockedException] if the file exists but
  /// cannot be opened with the stored key.
  static Future<PomoDatabase> openIn(
    Directory directory, {
    required KeyStore keys,
  }) async {
    directory.createSync(recursive: true);
    final file = File('${directory.path}${Platform.pathSeparator}$fileName');
    var key = await keys.read();
    if (key == null) {
      if (file.existsSync()) {
        throw const DatabaseLockedException(
          'the data file exists but its key is missing',
        );
      }
      key = randomHex(32);
      await keys.write(key);
      if (await keys.read() != key) {
        throw StateError('secure storage did not keep the database key');
      }
    }
    return open(file.path, key);
  }

  /// Opens (or creates) the encrypted file at [path] with [key]
  /// (64 lowercase hex characters).
  static PomoDatabase open(String path, String key) {
    if (!_keyPattern.hasMatch(key)) {
      throw ArgumentError('the database key must be 64 hex characters');
    }
    final db = sqlite3.open(path);
    try {
      // The key is plain hex, checked above, so it is safe to inline.
      db.execute("PRAGMA key = '$key'");
      try {
        db.select('SELECT count(*) FROM sqlite_master');
      } on SqliteException catch (e) {
        throw DatabaseLockedException('the key does not open the file ($e)');
      }
      db
        ..execute('PRAGMA journal_mode = WAL')
        ..execute('PRAGMA synchronous = NORMAL')
        ..execute('PRAGMA foreign_keys = ON');
      _migrate(db);
      return PomoDatabase._(db, path);
    } on Object {
      db.close();
      rethrow;
    }
  }

  /// Renames a locked file out of the way so the app can start over, and
  /// returns the new name. The old file stays on disk, still encrypted.
  static String setAside(Directory directory, DateTime now) {
    final base = '${directory.path}${Platform.pathSeparator}$fileName';
    final stamp = now.toUtc().millisecondsSinceEpoch;
    final target = '$base.locked-$stamp';
    File(base).renameSync(target);
    for (final suffix in ['-wal', '-shm']) {
      final extra = File('$base$suffix');
      if (extra.existsSync()) extra.renameSync('$target$suffix');
    }
    return target;
  }

  void close() => raw.close();

  /// Runs [action] in one transaction.
  T transaction<T>(T Function() action) {
    raw.execute('BEGIN IMMEDIATE');
    try {
      final result = action();
      raw.execute('COMMIT');
      return result;
    } on Object {
      raw.execute('ROLLBACK');
      rethrow;
    }
  }

  static void _migrate(Database db) {
    final from = db.userVersion;
    if (from > schemaVersion) {
      throw StateError(
        'the data file was written by a newer version of the app '
        '(schema $from > $schemaVersion)',
      );
    }
    if (from == schemaVersion) return;
    db.execute('BEGIN IMMEDIATE');
    try {
      if (from < 1) {
        db.execute(_schemaV1);
      }
      if (from < 2) {
        db.execute(_schemaV2);
      }
      if (from < 3) {
        db.execute(_schemaV3);
      }
      if (from < 4) {
        db.execute(_schemaV4);
      }
      db
        ..userVersion = schemaVersion
        ..execute('COMMIT');
    } on Object {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  /// Focus Log (Phase 4): sessions changed here and not yet in Notion
  /// (all of them at first, so the history is sent once), and the Notion
  /// row each one is in.
  static const _schemaV4 = '''
ALTER TABLE sessions ADD COLUMN dirty INTEGER NOT NULL DEFAULT 1;
ALTER TABLE sessions ADD COLUMN log_page TEXT;
CREATE INDEX sessions_unsent ON sessions (updated_at) WHERE dirty = 1;
''';

  /// App Blocker (Phase 2): whether a task blocks distracting apps.
  static const _schemaV3 = '''
ALTER TABLE tasks ADD COLUMN block_apps INTEGER NOT NULL DEFAULT 1;
''';

  /// Pauses for interruptions (Phase 1c).
  static const _schemaV2 = '''
ALTER TABLE sessions ADD COLUMN pauses INTEGER NOT NULL DEFAULT 0;
ALTER TABLE sessions ADD COLUMN paused_seconds INTEGER NOT NULL DEFAULT 0;
''';

  static const _schemaV1 = '''
CREATE TABLE tasks (
  id TEXT PRIMARY KEY NOT NULL,
  name TEXT NOT NULL,
  color INTEGER NOT NULL,
  focus_minutes INTEGER NOT NULL,
  cycles INTEGER NOT NULL,
  short_break_minutes INTEGER NOT NULL,
  long_break_minutes INTEGER NOT NULL,
  long_break_after INTEGER NOT NULL,
  exam_mode INTEGER NOT NULL DEFAULT 0,
  sort_order INTEGER NOT NULL DEFAULT 0,
  archived INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
) STRICT;

CREATE TABLE sessions (
  id TEXT PRIMARY KEY NOT NULL,
  task_id TEXT,
  task_name TEXT NOT NULL,
  task_color INTEGER NOT NULL,
  start_ms INTEGER NOT NULL,
  end_ms INTEGER NOT NULL,
  planned_seconds INTEGER NOT NULL,
  focused_seconds INTEGER NOT NULL,
  result TEXT NOT NULL CHECK (result IN ('completed', 'stopped')),
  cycle INTEGER NOT NULL,
  total_cycles INTEGER NOT NULL,
  device TEXT NOT NULL,
  deleted INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
) STRICT;

CREATE INDEX sessions_by_start ON sessions (start_ms);

CREATE TABLE kv (
  key TEXT PRIMARY KEY NOT NULL,
  value TEXT NOT NULL
) STRICT;
''';
}
