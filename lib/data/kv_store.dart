import 'dart:convert';

import 'pomo_database.dart';

/// Small settings and app state (the running timer, the chosen task...).
class KvStore {
  KvStore(this._db);

  final PomoDatabase _db;

  String? get(String key) {
    final rows = _db.raw.select('SELECT value FROM kv WHERE key = ?', [key]);
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  void set(String key, String value) {
    _db.raw.execute(
      'INSERT INTO kv (key, value) VALUES (?, ?) '
      'ON CONFLICT (key) DO UPDATE SET value = excluded.value',
      [key, value],
    );
  }

  void remove(String key) =>
      _db.raw.execute('DELETE FROM kv WHERE key = ?', [key]);

  /// Null when missing or not a JSON object.
  Map<String, Object?>? getJson(String key) {
    final text = get(key);
    if (text == null) return null;
    try {
      final value = jsonDecode(text);
      return value is Map<String, Object?> ? value : null;
    } on FormatException {
      return null;
    }
  }

  void setJson(String key, Map<String, Object?> value) =>
      set(key, jsonEncode(value));
}
