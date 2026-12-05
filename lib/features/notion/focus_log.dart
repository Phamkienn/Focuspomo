import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../domain/focus_session.dart';
import '../../domain/schedule.dart';
import '../../services/notion/notion_api.dart';
import '../../services/notion/notion_http.dart';
import 'notion_schema.dart';

/// The Focus Log database (Phase 4): one row per focus session, from every
/// device, so the tomatoes, statistics and calendar are the same on all of
/// them.
///
/// Its columns, by name (checked on each sync; see SECURITY.md):
///
/// | Column        | Kind      | Holds                               |
/// |---------------|-----------|-------------------------------------|
/// | Session       | Title     | the tag's name                      |
/// | Time          | Date      | start → end (UTC)                   |
/// | Focus (min)   | Number    | minutes of focus, 2 decimals        |
/// | Planned (min) | Number    | minutes planned                     |
/// | Result        | Select    | Completed / Stopped / Deleted       |
/// | Color         | Text      | the tag's color, #RRGGBB            |
/// | Cycle         | Text      | "2/4"                               |
/// | Pauses        | Number    | interruption pauses                 |
/// | Paused (min)  | Number    | minutes paused                      |
/// | Device        | Select    | Android / iPad / Windows            |
/// | Pomo ID       | Text      | the session's id in the app         |
///
/// A session deleted in the app stays as a row with Result "Deleted", so
/// the other devices delete it too.
abstract final class FocusLog {
  static const name = 'Focus Log';

  /// Column name → Notion's kind.
  static const columns = {
    'Session': 'title',
    'Time': 'date',
    'Focus (min)': 'number',
    'Planned (min)': 'number',
    'Result': 'select',
    'Color': 'rich_text',
    'Cycle': 'rich_text',
    'Pauses': 'number',
    'Paused (min)': 'number',
    'Device': 'select',
    'Pomo ID': 'rich_text',
  };

  static const completed = 'Completed';
  static const stopped = 'Stopped';
  static const deleted = 'Deleted';

  /// Is [sourceName] the Focus Log?
  static bool isNamed(String sourceName) =>
      ScheduleText.key(sourceName) == ScheduleText.key(name);

  static const _kindNames = {
    'title': 'Title',
    'date': 'Date',
    'number': 'Number',
    'select': 'Select',
    'rich_text': 'Text',
  };

  static String kindName(String kind) => _kindNames[kind] ?? kind;
}

/// The Focus Log this device writes to.
@immutable
class LogLink {
  const LogLink({required this.sourceId, required this.propertyIds});

  final String sourceId;

  /// The ids of its columns, to read only them.
  final List<String> propertyIds;

  Map<String, Object?> toJson() => {
    'sourceId': sourceId,
    'propertyIds': propertyIds,
  };

  static LogLink? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = NotionApi.normalizeId(json['sourceId']);
    final ids = json['propertyIds'];
    if (id == null || ids is! List) return null;
    return LogLink(
      sourceId: id,
      propertyIds: [
        for (final p in ids)
          if (p is String) p,
      ],
    );
  }

  @override
  bool operator ==(Object other) =>
      other is LogLink &&
      other.sourceId == sourceId &&
      listEquals(other.propertyIds, propertyIds);

  @override
  int get hashCode => Object.hash(sourceId, Object.hashAll(propertyIds));
}

/// Checks the Focus Log's columns: names exactly as in [FocusLog.columns]
/// (the app writes them by name) and their kinds.
@immutable
class LogCheck {
  const LogCheck({required this.problems, this.link});

  /// From GET /v1/data_sources/{id}.
  factory LogCheck.of(Json source) {
    final id = NotionApi.normalizeId(source['id']);
    final raw = source['properties'];
    final byName = <String, Json>{
      if (raw is Map)
        for (final MapEntry(:key, :value) in raw.entries)
          if (key is String && value is Json) key: value,
    };
    final problems = <String>[];
    final ids = <String>[];
    for (final MapEntry(key: name, value: kind) in FocusLog.columns.entries) {
      final p = byName[name];
      if (p == null) {
        problems.add(
          'Focus Log thiếu cột “$name” (kiểu ${FocusLog.kindName(kind)}).',
        );
      } else if (p['type'] != kind) {
        problems.add(
          'Cột “$name” của Focus Log phải là kiểu '
          '${FocusLog.kindName(kind)}.',
        );
      } else if (p['id'] case final String pid when pid.isNotEmpty) {
        ids.add(pid);
      }
    }
    return LogCheck(
      problems: problems,
      link: id == null || problems.isNotEmpty
          ? null
          : LogLink(sourceId: id, propertyIds: ids),
    );
  }

  final List<String> problems;
  final LogLink? link;

  bool get ok => link != null;
}

/// A Focus Log row, read back.
typedef LogRow = ({
  FocusSession session,
  bool deleted,
  String pageId,
  String edited,
});

/// Sessions as Focus Log rows, and back.
abstract final class LogRows {
  static final _sessionId = RegExp(r'^[A-Za-z0-9_-]{6,64}$');
  static final _color = RegExp(r'^#([0-9A-Fa-f]{6})$');
  static final _cycle = RegExp(r'^(\d{1,2})/(\d{1,2})$');

  /// Longest session a row may hold (a day).
  static const maxSeconds = 24 * 3600;

  /// The row's values (by column name), as POST/PATCH /v1/pages take them.
  static Json properties(FocusSession s, {bool deleted = false}) =>
      _properties(s, deleted: deleted, every: 1000);

  /// Would [a] and [b] make the same row? Notion may keep the times only
  /// to the minute, so a session read back from the Focus Log is the same
  /// as the one sent, and is not taken in again on every sync.
  static bool same(FocusSession a, FocusSession b) =>
      jsonEncode(_properties(a, every: 60000)) ==
      jsonEncode(_properties(b, every: 60000));

  /// [t] in UTC, cut down to whole [every] milliseconds (no fractions of a
  /// second: Notion reads plain ISO 8601).
  static String _time(DateTime t, int every) {
    final ms = t.toUtc().millisecondsSinceEpoch;
    return DateTime.fromMillisecondsSinceEpoch(
      ms - ms % every,
      isUtc: true,
    ).toIso8601String();
  }

  static Json _properties(
    FocusSession s, {
    required int every,
    bool deleted = false,
  }) {
    Json text(String value) => {
      'rich_text': [
        {
          'text': {'content': value},
        },
      ],
    };
    final result = deleted
        ? FocusLog.deleted
        : s.result == SessionResult.completed
        ? FocusLog.completed
        : FocusLog.stopped;
    final rgb = (s.taskColor & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
    return {
      'Session': {
        'title': [
          {
            'text': {'content': _cut(s.taskName, 100)},
          },
        ],
      },
      'Time': {
        'date': {'start': _time(s.start, every), 'end': _time(s.end, every)},
      },
      'Focus (min)': {'number': minutes(s.focusedSeconds)},
      'Planned (min)': {'number': minutes(s.plannedSeconds)},
      'Result': {
        'select': {'name': result},
      },
      'Color': text('#${rgb.toUpperCase()}'),
      'Cycle': text('${s.cycle}/${s.totalCycles}'),
      'Pauses': {'number': s.pauses},
      'Paused (min)': {'number': minutes(s.pausedSeconds)},
      'Device': {
        'select': {'name': deviceName(s.device)},
      },
      'Pomo ID': text(s.id),
    };
  }

  /// A new row of the Focus Log [sourceId].
  static Json create(String sourceId, FocusSession s, {bool deleted = false}) =>
      {
        'parent': {'type': 'data_source_id', 'data_source_id': sourceId},
        'properties': properties(s, deleted: deleted),
      };

  /// Seconds as minutes with two decimals: exact enough to give the same
  /// seconds back.
  static double minutes(int seconds) => (seconds / 60 * 100).round() / 100;

  static String deviceName(String device) => switch (device) {
    'android' => 'Android',
    'ios' => 'iPad',
    'windows' => 'Windows',
    _ => _cut(device, 20),
  };

  static String _device(String name) => switch (name) {
    'Android' => 'android',
    'iPad' || 'iOS' => 'ios',
    'Windows' => 'windows',
    _ => name.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), ''),
  };

  static String _cut(String s, int max) =>
      s.length <= max ? s : s.substring(0, max);

  /// A row as the query returns it; null when it is not one the app can
  /// trust (anything missing or out of range). [taskIdFor] finds this
  /// device's tag with that name.
  static LogRow? read(Json page, {String? Function(String name)? taskIdFor}) {
    final pageId = NotionApi.normalizeId(page['id']);
    final props = page['properties'];
    if (pageId == null || props is! Map) return null;
    Json? prop(String name) {
      final p = props[name];
      return p is Json ? p : null;
    }

    String text(String name, String kind) =>
        NotionPages.plainText(prop(name)?[kind]).trim();
    num? number(String name) {
      final n = prop(name)?['number'];
      return n is num && n.isFinite ? n : null;
    }

    String? select(String name) {
      final s = prop(name)?['select'];
      return s is Map && s['name'] is String ? s['name'] as String : null;
    }

    final id = text('Pomo ID', 'rich_text');
    if (!_sessionId.hasMatch(id)) return null;
    final result = select('Result');
    final deleted =
        result == FocusLog.deleted ||
        page['in_trash'] == true ||
        page['archived'] == true;
    if (!deleted &&
        result != FocusLog.completed &&
        result != FocusLog.stopped) {
      return null;
    }
    final date = prop('Time')?['date'];
    if (date is! Map) return null;
    final start = DateTime.tryParse('${date['start']}')?.toUtc();
    if (start == null || '${date['start']}'.length <= 10) return null;
    int? seconds(String name) {
      final m = number(name);
      if (m == null) return null;
      final s = (m * 60).round();
      return s < 0 || s > maxSeconds ? null : s;
    }

    final focused = seconds('Focus (min)') ?? (deleted ? 0 : null);
    if (focused == null) return null;
    final paused = seconds('Paused (min)') ?? 0;
    final rawEnd = date['end'];
    var end = rawEnd is String ? DateTime.tryParse(rawEnd)?.toUtc() : null;
    end ??= start.add(Duration(seconds: focused + paused));
    if (end.isBefore(start) || end.difference(start).inSeconds > maxSeconds) {
      return null;
    }
    final color = _color.firstMatch(text('Color', 'rich_text'));
    final cycle = _cycle.firstMatch(text('Cycle', 'rich_text'));
    var of = cycle == null ? 1 : int.parse(cycle.group(2)!);
    var at = cycle == null ? 1 : int.parse(cycle.group(1)!);
    if (of < 1) of = 1;
    if (at < 1 || at > of) at = 1;
    final pauses = number('Pauses')?.round() ?? 0;
    var name = text('Session', 'title');
    if (name.isEmpty) name = 'Không tên';
    final edited = page['last_edited_time'];
    return (
      session: FocusSession(
        id: id,
        taskId: taskIdFor?.call(name),
        taskName: _cut(name, 100),
        taskColor: color == null
            ? 0xFFB0A8A0
            : 0xFF000000 | int.parse(color.group(1)!, radix: 16),
        start: start,
        end: end,
        plannedSeconds: seconds('Planned (min)') ?? focused,
        focusedSeconds: focused,
        result: result == FocusLog.stopped
            ? SessionResult.stopped
            : SessionResult.completed,
        cycle: at,
        totalCycles: of,
        device: _device(select('Device') ?? ''),
        pauses: pauses.clamp(0, 99),
        pausedSeconds: paused,
      ),
      deleted: deleted,
      pageId: pageId,
      edited: edited is String ? edited : '',
    );
  }

  /// Every row the app writes passes the transport's own check.
  @visibleForTesting
  static bool allowed(Json body, {required bool create}) =>
      NotionHttp.allowedWrite(
        create ? 'POST' : 'PATCH',
        create ? 'pages' : 'pages/${'0' * 32}',
        create ? body : {'properties': body['properties']},
      );
}
