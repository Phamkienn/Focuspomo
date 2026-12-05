import 'package:pomo/features/notion/focus_log.dart';
import 'package:pomo/services/notion/notion_http.dart';

import 'fake_notion.dart';
import 'fake_schedule.dart';

/// A made-up Focus Log database next to [FakeSchedule], shaped like
/// Notion's API returns it. Rows are kept as Notion would keep them, so
/// tests can check what ended up in "Notion" and share it between devices.
class FakeFocusLog {
  FakeFocusLog(this.schedule) : _inner = schedule.notion.fallback! {
    schedule.notion.fallback = (r) async => await _answer(r) ?? await _inner(r);
  }

  /// FakeSchedule's answers (searches show both databases).
  final Handler _inner;

  static const sourceId = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

  final FakeSchedule schedule;
  FakeNotion get notion => schedule.notion;

  /// Rows by page id.
  final rows = <String, FakeLogRow>{};

  /// The columns: change one to test the check.
  final columns = Map.of(FocusLog.columns);

  /// Off: the connection lacks Insert content (Notion answers 403).
  bool canInsert = true;

  /// Off: times are kept to the minute (as Notion may keep them).
  bool keepsSeconds = false;

  var _next = 0x5000;
  var _minute = 0;

  String _id() => (_next++).toRadixString(16).padLeft(32, '0');

  /// Notion keeps edit times to the minute.
  String _edited() => DateTime.utc(
    2026,
    12,
    1,
  ).add(Duration(minutes: _minute++)).toIso8601String();

  List<FakeLogRow> get live => [
    for (final r in rows.values)
      if (!r.trashed) r,
  ];

  /// The row of session [id].
  FakeLogRow? row(String id) =>
      live.where((r) => r.text('Pomo ID') == id).firstOrNull;

  Map<String, Object?> get schema => {
    'object': 'data_source',
    'id': sourceId,
    'title': [
      {'plain_text': 'Focus Log'},
    ],
    'properties': {
      for (final (i, MapEntry(key: name, value: kind))
          in columns.entries.indexed)
        name: {'id': 'L$i', 'name': name, 'type': kind},
    },
  };

  Future<NotionResponse?> _answer(SentRequest r) async {
    final parts = r.path.split('/');
    final ok = FakeNotion.ok;
    switch ((r.method, parts)) {
      case ('POST', ['search']):
        final inner = await _inner(r);
        final kind = (r.body?['filter'] as Map)['value'];
        final results = [
          ...((inner.json as Map)['results'] as List),
          if (kind == 'data_source')
            schema
          else ...[
            for (final x in live) x.json(),
          ],
        ];
        return ok({'results': results, 'has_more': false});
      case ('GET', ['data_sources', sourceId]):
        return ok(schema);
      case ('POST', ['data_sources', sourceId, 'query']):
        final filter = r.body?['filter'];
        String? after;
        if (filter is Map) {
          after = (filter['last_edited_time'] as Map)['on_or_after'] as String;
        }
        final found = [
          for (final x in live)
            if (after == null || x.edited.compareTo(after) >= 0) x,
        ]..sort((a, b) => a.edited.compareTo(b.edited));
        return ok({
          'results': [for (final x in found) x.json()],
          'has_more': false,
        });
      case ('POST', ['pages']):
        final parent = r.body!['parent'] as Map;
        if (parent['data_source_id'] != sourceId) return null;
        if (!canInsert) {
          return const NotionResponse(403, {'code': 'restricted_resource'});
        }
        final row = FakeLogRow(_id(), _edited())
          ..set(r.body!['properties'] as Map, columns, minutes: !keepsSeconds);
        if (row.unknownColumn != null) {
          return const NotionResponse(400, {'code': 'validation_error'});
        }
        rows[row.id] = row;
        return ok(row.json());
      case ('PATCH', ['pages', final id]) when rows.containsKey(id):
        final row = rows[id]!;
        if (row.trashed) {
          return const NotionResponse(400, {'code': 'validation_error'});
        }
        row
          ..set(r.body!['properties'] as Map, columns, minutes: !keepsSeconds)
          ..edited = _edited();
        return ok(row.json());
      case ('PATCH', ['pages', _]):
        // A Focus Log write to a page without "Pomo ID" (a Schedule row):
        // Notion refuses it.
        final props = r.body?['properties'];
        if (props is Map && props.containsKey('Pomo ID')) {
          return const NotionResponse(400, {'code': 'validation_error'});
        }
        return null;
    }
    return null;
  }
}

class FakeLogRow {
  FakeLogRow(this.id, this.edited);

  final String id;
  String edited;
  bool trashed = false;

  /// Values as Notion returns them, by column name.
  final values = <String, Map<String, Object?>>{};

  /// A column the Focus Log does not have (Notion refuses the write).
  String? unknownColumn;

  /// [minutes]: dates lose their seconds.
  void set(
    Map<Object?, Object?> properties,
    Map<String, String> columns, {
    bool minutes = false,
  }) {
    for (final MapEntry(:key, :value) in properties.entries) {
      final name = key! as String;
      final kind = columns[name];
      if (kind == null) {
        unknownColumn = name;
        continue;
      }
      final v = (value! as Map)[kind];
      values[name] = {
        'id': 'x',
        'type': kind,
        kind: switch (kind) {
          'title' || 'rich_text' => [
            for (final part in v! as List)
              {
                'type': 'text',
                'text': (part as Map)['text'],
                'plain_text': (part['text'] as Map)['content'],
              },
          ],
          'date' when minutes && v is Map => {
            for (final MapEntry(:key, :value) in v.entries)
              key: value is String ? _minute(value) : value,
          },
          _ => v,
        },
      };
    }
  }

  static String _minute(String iso) {
    final t = DateTime.parse(iso).toUtc();
    return DateTime.utc(
      t.year,
      t.month,
      t.day,
      t.hour,
      t.minute,
    ).toIso8601String();
  }

  String text(String name) {
    final v = values[name];
    final parts = v?[v['type']];
    if (parts is! List) return '';
    return parts.map((p) => (p as Map)['plain_text']).join();
  }

  Object? value(String name) {
    final v = values[name];
    return v?[v['type']];
  }

  Map<String, Object?> json() => {
    'object': 'page',
    'id': id,
    'last_edited_time': edited,
    'in_trash': trashed,
    'parent': {
      'type': 'data_source_id',
      'data_source_id': FakeFocusLog.sourceId,
    },
    'properties': values,
  };
}
