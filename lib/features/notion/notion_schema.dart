import 'package:flutter/foundation.dart';

import '../../domain/schedule.dart';
import '../../services/notion/notion_api.dart';

/// The ids of the four Schedule columns the app uses.
@immutable
class NotionProps {
  const NotionProps({
    required this.title,
    required this.date,
    required this.status,
    required this.type,
  });

  final String title;
  final String date;
  final String status;
  final String type;

  List<String> get all => [title, date, status, type];

  Map<String, Object?> toJson() => {
    'title': title,
    'date': date,
    'status': status,
    'type': type,
  };

  static NotionProps? fromJson(Object? json) {
    if (json is! Map) return null;
    final [title, date, status, type] = [
      for (final k in ['title', 'date', 'status', 'type']) json[k],
    ];
    if (title is! String ||
        date is! String ||
        status is! String ||
        type is! String) {
      return null;
    }
    return NotionProps(title: title, date: date, status: status, type: type);
  }
}

/// A Task type option: "🎧 Listening", green.
@immutable
class NotionOption {
  const NotionOption(this.name, this.color);

  final String name;

  /// Notion's color name: default, gray, brown, orange, yellow, green,
  /// blue, purple, pink, red.
  final String color;

  Map<String, Object?> toJson() => {'name': name, 'color': color};

  static NotionOption? fromJson(Object? json) {
    if (json is! Map) return null;
    final name = json['name'];
    final color = json['color'];
    if (name is! String) return null;
    return NotionOption(name, color is String ? color : 'default');
  }

  @override
  bool operator ==(Object other) =>
      other is NotionOption && other.name == name && other.color == color;

  @override
  int get hashCode => Object.hash(name, color);
}

/// Checks the Schedule's columns: names and kinds (PLAN 1.4). Anything
/// wrong stops the sync before it writes anything.
@immutable
class SchemaCheck {
  const SchemaCheck({
    required this.problems,
    this.props,
    this.types = const [],
    this.notStarted = 'Not started',
    this.inProgress = 'In progress',
    this.done = 'Done',
  });

  static const titleName = 'Task name';
  static const dateName = 'Due date';
  static const statusName = 'Status';
  static const typeName = 'Task type';

  /// In Vietnamese, one per column that is wrong.
  final List<String> problems;
  final NotionProps? props;
  final List<NotionOption> types;

  /// The Status options, spelled as in Notion.
  final String notStarted;
  final String inProgress;
  final String done;

  bool get ok => problems.isEmpty && props != null;

  static const _kinds = {
    'title': 'Title',
    'date': 'Date',
    'status': 'Status',
    'multi_select': 'Multi-select',
    'select': 'Select',
    'rich_text': 'Text',
    'number': 'Number',
    'checkbox': 'Checkbox',
    'people': 'Person',
  };

  static String _kind(Object? type) =>
      _kinds[type] ?? (type is String ? type : '?');

  /// Checks a data source as GET /v1/data_sources/{id} returns it.
  factory SchemaCheck.of(Json source) {
    final raw = source['properties'];
    final properties = <String, Json>{
      if (raw is Map)
        for (final value in raw.values)
          if (value is Json && value['name'] is String)
            ScheduleText.key(value['name'] as String): value,
    };
    final problems = <String>[];
    String? id(String name, String type) {
      final p = properties[ScheduleText.key(name)];
      if (p == null) {
        problems.add('Không thấy cột “$name” (kiểu ${_kind(type)}).');
        return null;
      }
      if (p['type'] != type) {
        problems.add(
          'Cột “$name” phải là kiểu ${_kind(type)}, '
          'đang là kiểu ${_kind(p['type'])}.',
        );
        return null;
      }
      final value = p['id'];
      return value is String && value.isNotEmpty ? value : null;
    }

    final title = id(titleName, 'title');
    final date = id(dateName, 'date');
    final status = id(statusName, 'status');
    final type = id(typeName, 'multi_select');

    List<Json> options(String name, String type) {
      final p = properties[ScheduleText.key(name)];
      final inner = p?[type];
      final list = inner is Map ? inner['options'] : null;
      return [
        if (list is List)
          for (final o in list)
            if (o is Json && o['name'] is String) o,
      ];
    }

    final statusNames = [
      for (final o in options(statusName, 'status')) o['name'] as String,
    ];
    String? statusOption(String wanted, {bool required = true}) {
      for (final name in statusNames) {
        if (ScheduleText.key(name) == ScheduleText.key(wanted)) return name;
      }
      if (required && status != null) {
        problems.add('Cột “$statusName” thiếu lựa chọn “$wanted”.');
      }
      return null;
    }

    final notStarted = statusOption('Not started', required: false);
    final inProgress = statusOption('In progress');
    final done = statusOption('Done');

    final props =
        title != null && date != null && status != null && type != null
        ? NotionProps(title: title, date: date, status: status, type: type)
        : null;
    return SchemaCheck(
      problems: problems,
      props: props,
      types: [
        for (final o in options(typeName, 'multi_select'))
          NotionOption(
            o['name'] as String,
            o['color'] is String ? o['color'] as String : 'default',
          ),
      ],
      notStarted: notStarted ?? 'Not started',
      inProgress: inProgress ?? 'In progress',
      done: done ?? 'Done',
    );
  }
}

/// A data source the integration can see.
@immutable
class NotionSource {
  const NotionSource(this.id, this.name);

  final String id;
  final String name;

  static NotionSource? from(Json json) {
    final id = NotionApi.normalizeId(json['id']);
    if (id == null) return null;
    final name = NotionPages.plainText(json['title']).trim();
    return NotionSource(id, name.isEmpty ? 'Không tên' : name);
  }
}

/// What the integration can see besides the Schedule (PLAN 1.4: anything
/// more gets a red warning).
@immutable
class AccessReport {
  const AccessReport({
    this.otherSources = const [],
    this.otherPages = 0,
    this.otherPageTitles = const [],
    this.schedulePages = 0,
    this.focusLog = false,
  });

  final List<String> otherSources;
  final int otherPages;

  /// A few of them, to say which.
  final List<String> otherPageTitles;
  final int schedulePages;

  /// The Focus Log is there too (expected).
  final bool focusLog;

  bool get clean => otherSources.isEmpty && otherPages == 0;

  /// Rows of [chosen] (and of the Focus Log [log]) are fine; everything
  /// else is "more than needed".
  factory AccessReport.of({
    required List<Json> sources,
    required List<Json> pages,
    required String chosen,
    String? log,
  }) {
    final others = <String>[];
    for (final s in sources) {
      final source = NotionSource.from(s);
      if (source != null && source.id != chosen && source.id != log) {
        others.add(source.name);
      }
    }
    var mine = 0, extra = 0;
    final titles = <String>[];
    for (final page in pages) {
      final parent = page['parent'];
      final source = parent is Map && parent['type'] == 'data_source_id'
          ? NotionApi.normalizeId(parent['data_source_id'])
          : null;
      if (source == chosen) {
        mine++;
      } else if (source != null && source == log) {
        // A Focus Log row.
      } else {
        extra++;
        if (titles.length < 5) {
          final title = NotionPages.title(page);
          titles.add(title.isEmpty ? 'Không tên' : title);
        }
      }
    }
    return AccessReport(
      otherSources: others,
      otherPages: extra,
      otherPageTitles: titles,
      schedulePages: mine,
      focusLog: log != null,
    );
  }

  /// One line for the sync log and the Notion screen.
  String get summary {
    if (clean) {
      return 'Chỉ thấy Schedule ($schedulePages dòng)'
          '${focusLog ? ' và Focus Log' : ''}.';
    }
    final parts = [
      if (otherSources.isNotEmpty) '${otherSources.length} database khác',
      if (otherPages > 0) '$otherPages trang ngoài Schedule',
    ];
    return 'Connection thấy thêm ${parts.join(' và ')}.';
  }
}

/// Reading pages and blocks as the Notion API returns them.
abstract final class NotionPages {
  /// Joins a rich text array.
  static String plainText(Object? richText) {
    if (richText is! List) return '';
    final out = StringBuffer();
    for (final part in richText) {
      if (part is Map && part['plain_text'] is String) {
        out.write(part['plain_text']);
      }
    }
    return out.toString();
  }

  /// A page's title, whatever its title property is called.
  static String title(Json page) {
    final properties = page['properties'];
    if (properties is! Map) return '';
    for (final value in properties.values) {
      if (value is Map && value['type'] == 'title') {
        return plainText(value['title']).trim();
      }
    }
    return '';
  }

  static bool _trashed(Json json) =>
      json['in_trash'] == true || json['archived'] == true;

  static Json? _property(Json page, String id) {
    final properties = page['properties'];
    if (properties is! Map) return null;
    for (final value in properties.values) {
      if (value is Json && value['id'] == id) return value;
    }
    return null;
  }

  /// A Schedule row; null when trashed, undated or not readable.
  static ScheduleEntry? entry(Json page, NotionProps props) {
    if (_trashed(page)) return null;
    final id = NotionApi.normalizeId(page['id']);
    if (id == null) return null;
    final date = _property(page, props.date)?['date'];
    if (date is! Map) return null;
    final day = ScheduleText.parseDay(date['start']);
    if (day == null) return null;
    final status = _property(page, props.status)?['status'];
    final types = _property(page, props.type)?['multi_select'];
    final title = plainText(_property(page, props.title)?['title']).trim();
    final edited = page['last_edited_time'];
    return ScheduleEntry(
      pageId: id,
      title: title.isEmpty ? 'Không tên' : title,
      day: day,
      endDay: ScheduleText.parseDay(date['end']),
      status: status is Map && status['name'] is String
          ? status['name'] as String
          : null,
      types: [
        if (types is List)
          for (final t in types)
            if (t is Map && t['name'] is String) t['name'] as String,
      ],
      edited: edited is String ? edited : '',
      at: ScheduleText.parseTime(date['start']),
    );
  }

  /// The top-level to-dos of a page.
  static List<ScheduleBlock> todos(List<Json> children) => [
    for (final block in children)
      if (block['type'] == 'to_do' && !_trashed(block)) ?_todo(block),
  ];

  static ScheduleBlock? _todo(Json block) {
    final id = NotionApi.normalizeId(block['id']);
    final todo = block['to_do'];
    if (id == null || todo is! Map) return null;
    final text = plainText(todo['rich_text']).trim();
    if (text.isEmpty) return null;
    return ScheduleBlock(id: id, text: text, checked: todo['checked'] == true);
  }

  /// The status of a page read with only the status property; throws when
  /// the page is not a row of [dataSourceId].
  static String? statusOf(Json page, String dataSourceId, String statusId) {
    final parent = page['parent'];
    final inSchedule =
        parent is Map &&
        parent['type'] == 'data_source_id' &&
        NotionApi.normalizeId(parent['data_source_id']) == dataSourceId;
    if (!inSchedule || _trashed(page)) throw const OutsideSchedule();
    final status = _property(page, statusId)?['status'];
    return status is Map && status['name'] is String
        ? status['name'] as String
        : null;
  }
}

/// A write was asked for something that is not a row of the Schedule (or
/// is in the trash): the app does not write it.
class OutsideSchedule implements Exception {
  const OutsideSchedule();
}
