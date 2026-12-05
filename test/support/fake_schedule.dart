import 'package:pomo/domain/schedule.dart';
import 'package:pomo/services/notion/notion_http.dart';

import 'fake_notion.dart';

/// A made-up Schedule database inside [FakeNotion], shaped like Notion's
/// API (version 2025-09-03) returns it. Writes change it, so tests can
/// check what ended up in "Notion".
class FakeSchedule {
  FakeSchedule(this.notion) {
    notion.fallback = _answer;
  }

  final FakeNotion notion;

  static const sourceId = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
  static const databaseId = 'dddddddddddddddddddddddddddddddd';

  /// Made up, built at run time (no token-looking text in the repo).
  static final token = 'ntn_${'x1' * 23}';

  /// Column ids, as Notion makes them.
  static const titleId = 'title';
  static const dateId = 'D%3Fq1';
  static const statusId = 'S%5Ez2';
  static const typeId = 'T%7Dw3';
  static const assigneeId = 'P%40e4';

  final pages = <String, FakePage>{};

  /// Pages the integration can also see, outside the Schedule.
  final otherPages = <String>[];

  /// Change a column to test the structure check.
  String dateType = 'date';

  var _next = 0x100;
  String _id() => (_next++).toRadixString(16).padLeft(32, '0');

  FakePage add(
    String title,
    DateTime day, {
    DateTime? end,
    DateTime? at,
    String status = 'Not started',
    List<String> types = const [],
    List<String> todos = const [],
  }) {
    final page = FakePage(
      id: _id(),
      title: title,
      day: day,
      end: end,
      at: at,
      status: status,
      types: types,
      todos: [for (final text in todos) FakeTodo(_id(), text)],
    );
    pages[page.id] = page;
    return page;
  }

  FakeTodo todo(String text) =>
      pages.values.expand((p) => p.todos).firstWhere((t) => t.text == text);

  FakePage page(String title) =>
      pages.values.firstWhere((p) => p.title == title);

  Map<String, Object?> get schema => {
    'object': 'data_source',
    'id': sourceId,
    'title': [
      {'plain_text': 'Schedule '},
    ],
    'parent': {'type': 'database_id', 'database_id': databaseId},
    'properties': {
      'Task name': {'id': titleId, 'name': 'Task name', 'type': 'title'},
      'Due date': {'id': dateId, 'name': 'Due date', 'type': dateType},
      'Status': {
        'id': statusId,
        'name': 'Status',
        'type': 'status',
        'status': {
          'options': [
            for (final name in ['Not started', 'In progress', 'Done'])
              {'name': name, 'color': 'default'},
          ],
        },
      },
      'Task type': {
        'id': typeId,
        'name': 'Task type',
        'type': 'multi_select',
        'multi_select': {
          'options': [
            {'name': '🎧 Listening', 'color': 'green'},
            {'name': '🔤 Vocabulary', 'color': 'purple'},
            {'name': '📝 Mock Test', 'color': 'red'},
          ],
        },
      },
      'Assignee': {'id': assigneeId, 'name': 'Assignee', 'type': 'people'},
    },
  };

  NotionResponse _answer(SentRequest r) {
    final parts = r.path.split('/');
    final ok = FakeNotion.ok;
    switch ((r.method, parts)) {
      case ('POST', ['search']):
        final kind = (r.body?['filter'] as Map)['value'];
        return ok({
          'results': kind == 'data_source'
              ? [schema]
              : [
                  for (final p in pages.values) p.json(null),
                  for (final title in otherPages)
                    {
                      'object': 'page',
                      'id': _id(),
                      'parent': {'type': 'workspace', 'workspace': true},
                      'properties': {
                        'title': {
                          'id': 'title',
                          'type': 'title',
                          'title': [
                            {'plain_text': title},
                          ],
                        },
                      },
                    },
                ],
          'has_more': false,
        });
      case ('GET', ['data_sources', sourceId]):
        return ok(schema);
      case ('POST', ['data_sources', sourceId, 'query']):
        final props = r.query?['filter_properties'];
        return ok({
          'results': [
            for (final p in pages.values)
              if (_matches(p, r.body?['filter'])) p.json(props),
          ],
          'has_more': false,
        });
      case ('GET', ['pages', final id]) when pages.containsKey(id):
        return ok(pages[id]!.json(r.query?['filter_properties']));
      case ('GET', ['blocks', final id, 'children']) when pages.containsKey(id):
        return ok({
          'results': [
            for (final t in pages[id]!.todos) t.json(id),
            {
              'object': 'block',
              'id': _id(),
              'type': 'paragraph',
              'paragraph': {'rich_text': <Object?>[]},
            },
          ],
          'has_more': false,
        });
      case ('GET', ['blocks', final id]):
        for (final p in pages.values) {
          for (final t in p.todos) {
            if (t.id == id) return ok(t.json(p.id));
          }
        }
      case ('PATCH', ['pages', final id]) when pages.containsKey(id):
        final props = r.body!['properties'] as Map;
        final status = (props[statusId] as Map)['status'] as Map;
        final page = pages[id]!;
        page.status = status['name'] as String;
        page.edits++;
        return ok(pages[id]!.json(null));
      case ('PATCH', ['blocks', final id]):
        for (final p in pages.values) {
          for (final t in p.todos) {
            if (t.id == id) {
              t.checked = true;
              p.edits++;
              return ok(t.json(p.id));
            }
          }
        }
    }
    return const NotionResponse(404, {'code': 'object_not_found'});
  }

  /// The filter the app sends: (Status ≠ Done) or (Due date = day).
  /// Notion's filter rules, as far as the app uses them: or/and, status
  /// does_not_equal, date equals / on_or_after / on_or_before (a range is
  /// compared by its start).
  static bool _matches(FakePage p, Object? filter) {
    if (filter is! Map) return true;
    if (filter['or'] case final List<Object?> any) {
      return any.any((f) => _matches(p, f));
    }
    if (filter['and'] case final List<Object?> all) {
      return all.every((f) => _matches(p, f));
    }
    final day = ScheduleText.dateKey(p.day);
    return switch (filter) {
      {'status': {'does_not_equal': final String done}} => p.status != done,
      {'date': {'equals': final String d}} => day == d,
      {'date': {'on_or_after': final String d}} => day.compareTo(d) >= 0,
      {'date': {'on_or_before': final String d}} => day.compareTo(d) <= 0,
      _ => throw ArgumentError('filter the fake does not know: $filter'),
    };
  }

  /// Every request asked only for the four columns (never Assignee).
  bool get onlyNeededColumns => notion.sent
      .where((r) => r.query?['filter_properties'] != null)
      .every((r) => !r.query!['filter_properties']!.contains(assigneeId));

  static bool allowed(SentRequest r) =>
      NotionHttp.allowedRequest(r.method, r.path);
}

class FakePage {
  FakePage({
    required this.id,
    required this.title,
    required this.day,
    required this.status,
    required this.types,
    required this.todos,
    this.end,
    this.at,
  });

  final String id;
  final String title;
  final DateTime day;
  final DateTime? end;

  /// A time of day on [day] (the Due date then has one).
  final DateTime? at;
  String status;
  final List<String> types;
  final List<FakeTodo> todos;
  int edits = 0;

  Map<String, Object?> json(List<String>? only) {
    final all = <String, Map<String, Object?>>{
      'Task name': {
        'id': FakeSchedule.titleId,
        'type': 'title',
        'title': [
          {'plain_text': title},
        ],
      },
      'Due date': {
        'id': FakeSchedule.dateId,
        'type': 'date',
        'date': {
          'start': at?.toIso8601String() ?? ScheduleText.dateKey(day),
          'end': end == null ? null : ScheduleText.dateKey(end!),
          'time_zone': null,
        },
      },
      'Status': {
        'id': FakeSchedule.statusId,
        'type': 'status',
        'status': {'name': status},
      },
      'Task type': {
        'id': FakeSchedule.typeId,
        'type': 'multi_select',
        'multi_select': [
          for (final t in types) {'name': t},
        ],
      },
      'Assignee': {
        'id': FakeSchedule.assigneeId,
        'type': 'people',
        'people': [
          {'object': 'user', 'id': 'someone'},
        ],
      },
    };
    return {
      'object': 'page',
      'id': id,
      'last_edited_time':
          '2026-12-01T00:00:${edits.toString().padLeft(2, '0')}.000Z',
      'in_trash': false,
      'parent': {
        'type': 'data_source_id',
        'data_source_id': FakeSchedule.sourceId,
        'database_id': FakeSchedule.databaseId,
      },
      'properties': {
        for (final MapEntry(:key, :value) in all.entries)
          if (only == null || only.contains(value['id'])) key: value,
      },
    };
  }
}

class FakeTodo {
  FakeTodo(this.id, this.text);

  final String id;
  final String text;
  bool checked = false;

  Map<String, Object?> json(String pageId) => {
    'object': 'block',
    'id': id,
    'type': 'to_do',
    'parent': {'type': 'page_id', 'page_id': pageId},
    'to_do': {
      'rich_text': [
        {'plain_text': text},
      ],
      'checked': checked,
    },
  };
}
