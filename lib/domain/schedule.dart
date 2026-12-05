import 'package:flutter/foundation.dart';

/// A study block: one top-level to-do of a Schedule page, e.g.
/// "Block 2 · Listening (10–15 min): Part 2, 25 questions".
@immutable
class ScheduleBlock {
  const ScheduleBlock({
    required this.id,
    required this.text,
    this.checked = false,
  });

  /// The to-do's Notion block id; null when a page without to-dos is run
  /// as one block.
  final String? id;

  /// The to-do's whole text.
  final String text;

  /// Ticked in Notion: already done.
  final bool checked;

  /// "Listening".
  String get name => ScheduleText.blockName(text);

  /// Planned study time, or null when the text gives none.
  (int, int)? get minutes => ScheduleText.duration(text);

  /// Where this block's tick lives: its to-do, or the page itself.
  String key(String pageId) => id ?? 'page:$pageId';

  Map<String, Object?> toJson() => {'id': id, 'text': text, 'checked': checked};

  static ScheduleBlock? fromJson(Object? json) {
    if (json is! Map) return null;
    final text = json['text'];
    if (text is! String) return null;
    final id = json['id'];
    return ScheduleBlock(
      id: id is String ? id : null,
      text: text,
      checked: json['checked'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ScheduleBlock &&
      other.id == id &&
      other.text == text &&
      other.checked == checked;

  @override
  int get hashCode => Object.hash(id, text, checked);
}

/// One row of the Schedule database: a study session on one day, or (when
/// its date spans several days) a long goal.
@immutable
class ScheduleEntry {
  const ScheduleEntry({
    required this.pageId,
    required this.title,
    required this.day,
    this.endDay,
    this.status,
    this.types = const [],
    this.blocks = const [],
    this.edited = '',
    this.at,
    this.read,
  });

  final String pageId;
  final String title;

  /// The local day the row is due (its start date).
  final DateTime day;

  /// The last day of a date range.
  final DateTime? endDay;

  /// "Not started", "In progress"...
  final String? status;

  /// Task type options of the row, emoji included ("🎧 Listening").
  final List<String> types;

  /// Top-level to-dos, in page order (empty until the page was read).
  final List<ScheduleBlock> blocks;

  /// Notion's last_edited_time, to know when the page must be read again.
  final String edited;

  /// The time of day it is planned for (local), when its Due date has one.
  final DateTime? at;

  /// The [edited] stamp of the page when its to-dos were read; null when
  /// they never were. [blocks] are up to date when it equals [edited].
  final String? read;

  /// The to-dos in [blocks] are those of the page as it is now.
  bool get todosRead => read != null && read == edited;

  /// A goal over several days ("finish all 622 cards"): a banner, never
  /// split into cycles.
  bool get isGoal => endDay != null && endDay!.isAfter(day);

  /// What is left to study: the unticked to-dos, or (no to-dos at all) the
  /// whole page as one block.
  List<ScheduleBlock> get openBlocks {
    if (blocks.isEmpty) return [ScheduleBlock(id: null, text: title)];
    return [
      for (final b in blocks)
        if (!b.checked) b,
    ];
  }

  ScheduleEntry copyWith({
    List<ScheduleBlock>? blocks,
    String? status,
    String? read,
  }) => ScheduleEntry(
    pageId: pageId,
    title: title,
    day: day,
    endDay: endDay,
    status: status ?? this.status,
    types: types,
    blocks: blocks ?? this.blocks,
    edited: edited,
    at: at,
    read: read ?? this.read,
  );

  Map<String, Object?> toJson() => {
    'pageId': pageId,
    'title': title,
    'day': ScheduleText.dateKey(day),
    'endDay': endDay == null ? null : ScheduleText.dateKey(endDay!),
    'status': status,
    'types': types,
    'blocks': [for (final b in blocks) b.toJson()],
    'edited': edited,
    'at': at?.toUtc().toIso8601String(),
    'read': read,
  };

  static ScheduleEntry? fromJson(Object? json) {
    if (json is! Map) return null;
    final pageId = json['pageId'];
    final title = json['title'];
    final day = ScheduleText.parseDay(json['day']);
    if (pageId is! String || title is! String || day == null) return null;
    final types = json['types'];
    final blocks = json['blocks'];
    final status = json['status'];
    final edited = json['edited'];
    final at = json['at'];
    final read = json['read'];
    final list = [
      if (blocks is List)
        for (final b in blocks) ?ScheduleBlock.fromJson(b),
    ];
    return ScheduleEntry(
      pageId: pageId,
      title: title,
      day: day,
      endDay: ScheduleText.parseDay(json['endDay']),
      status: status is String ? status : null,
      types: [
        if (types is List)
          for (final t in types)
            if (t is String) t,
      ],
      blocks: list,
      edited: edited is String ? edited : '',
      at: at is String ? DateTime.tryParse(at)?.toLocal() : null,
      read: read is String
          ? read
          // Saved before v0.7.0: to-dos found means they were read.
          : !json.containsKey('read') && list.isNotEmpty && edited is String
          ? edited
          : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ScheduleEntry &&
      other.pageId == pageId &&
      other.title == title &&
      other.day == day &&
      other.endDay == endDay &&
      other.status == status &&
      listEquals(other.types, types) &&
      listEquals(other.blocks, blocks) &&
      other.edited == edited &&
      other.at == at &&
      other.read == read;

  @override
  int get hashCode => Object.hash(
    pageId,
    title,
    day,
    endDay,
    status,
    Object.hashAll(types),
    Object.hashAll(blocks),
    edited,
    at,
    read,
  );
}

/// Reading the words people write in a Schedule page.
abstract final class ScheduleText {
  /// "15–20 min", "20m", "20 phút", "in 120 min".
  static final _minutes = RegExp(
    r'(?<![\p{L}\p{N}.,])(\d{1,3})(?:\s*(?:–|—|-|~|to|đến)\s*(\d{1,3}))?'
    r'\s*(?:minutes|minute|mins|min|phút|ph|p|m)(?![\p{L}\p{N}])',
    unicode: true,
    caseSensitive: false,
  );

  /// "1h", "1h30", "2 hours", "1 giờ 30".
  static final _hours = RegExp(
    r'(?<![\p{L}\p{N}.,])(\d{1,2})\s*(?:hours|hour|hrs|hr|h|giờ|tiếng)'
    r'(?:\s*(\d{1,2})\s*(?:minutes|mins|min|phút|p|m)?)?(?![\p{L}\p{N}])',
    unicode: true,
    caseSensitive: false,
  );

  /// Longest block worth reading as a duration (10 hours).
  static const maxMinutes = 600;

  /// The first study time written in [text], as (shortest, longest)
  /// minutes; null when there is none. "30 Qs" or "20 new words" are not
  /// times.
  static (int, int)? duration(String text) {
    (int, int)? best;
    var at = -1;
    for (final m in _minutes.allMatches(text)) {
      final a = int.parse(m.group(1)!);
      final b = m.group(2) == null ? a : int.parse(m.group(2)!);
      final range = _range(a, b);
      if (range != null) {
        best = range;
        at = m.start;
        break;
      }
    }
    for (final m in _hours.allMatches(text)) {
      if (at >= 0 && m.start > at) break;
      final h = int.parse(m.group(1)!);
      final extra = m.group(2) == null ? 0 : int.parse(m.group(2)!);
      if (extra >= 60) continue;
      final range = _range(h * 60 + extra, h * 60 + extra);
      if (range != null) return range;
    }
    return best;
  }

  static (int, int)? _range(int a, int b) {
    final lo = a < b ? a : b;
    final hi = a < b ? b : a;
    if (lo < 1 || hi > maxMinutes) return null;
    return (lo, hi);
  }

  static final _leadingSymbols = RegExp(r'^[^\p{L}\p{N}]+', unicode: true);
  static final _trailingSymbols = RegExp(r'[^\p{L}\p{N})]+$', unicode: true);
  static final _spaces = RegExp(r'\s+');
  static final _blockNumber = RegExp(
    r'^(?:block|khối|phần|bước|step)\s*\d+$',
    caseSensitive: false,
  );

  /// "Block 2 · Listening (10–15 min): …" → "Listening". Without "·", the
  /// words before ":" or "(".
  static String blockName(String text) {
    var s = text.trim();
    final dot = s.indexOf('·');
    if (dot >= 0) s = s.substring(dot + 1);
    s = _beforeDetails(s);
    if (_blockNumber.hasMatch(s.trim())) {
      // "Block 1: Vocabulary (10 min)".
      final colon = text.indexOf(':');
      if (colon >= 0) s = _beforeDetails(text.substring(colon + 1));
    }
    s = s
        .replaceAll(_minutes, '')
        .replaceAll(_hours, '')
        .replaceAll(_spaces, ' ')
        .replaceFirst(_leadingSymbols, '')
        .replaceFirst(_trailingSymbols, '')
        .trim();
    if (s.isEmpty) {
      s = text.trim().replaceFirst(_leadingSymbols, '').trim();
    }
    if (s.length > 40) s = '${s.substring(0, 39).trimRight()}…';
    return s.isEmpty ? 'Block' : s;
  }

  static String _beforeDetails(String s) {
    final cut = s.indexOf(RegExp(r'[(:]'));
    return cut > 0 ? s.substring(0, cut) : s;
  }

  /// "🎧 Listening" → "Listening".
  static String plain(String name) =>
      name.replaceFirst(_leadingSymbols, '').replaceAll(_spaces, ' ').trim();

  /// Lower case, symbols and extra spaces gone: for comparing names.
  static String key(String name) =>
      plain(name)
          .toLowerCase()
          .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
          .trim();

  /// The Task type option a block called [blockName] belongs to, or null.
  /// "Full Mock Test" → "📝 Mock Test", "Re-listen to Part 3" →
  /// "🎧 Listening".
  static String? matchType(String blockName, List<String> options) {
    final name = key(blockName);
    if (name.isEmpty) return null;
    String? best;
    var bestScore = 0;
    for (final option in options) {
      final o = key(option);
      if (o.isEmpty) continue;
      var score = 0;
      if (o == name) {
        score = 4;
      } else if (name.contains(o)) {
        score = 3;
      } else if (o.contains(name) && name.length >= 4) {
        score = 2;
      } else if (o.length >= 5 && name.contains(o.substring(0, 5))) {
        // "listening" ~ "re listen".
        score = 1;
      }
      if (score > bestScore ||
          (score == bestScore && score > 0 && o.length > key(best!).length)) {
        best = option;
        bestScore = score;
      }
    }
    return best;
  }

  /// "2026-12-07" (local day).
  static String dateKey(DateTime day) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${day.year.toString().padLeft(4, '0')}-${two(day.month)}-'
        '${two(day.day)}';
  }

  /// A Notion date ("2026-12-07" or "2026-12-07T19:00:00.000+07:00") as a
  /// local day at midnight; null when it is not a date.
  static DateTime? parseDay(Object? value) {
    if (value is! String || value.length < 10) return null;
    if (value.length == 10) {
      final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
      if (m == null) return null;
      final y = int.parse(m.group(1)!);
      final mo = int.parse(m.group(2)!);
      final d = int.parse(m.group(3)!);
      if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
      return DateTime(y, mo, d);
    }
    final t = DateTime.tryParse(value)?.toLocal();
    return t == null ? null : DateTime(t.year, t.month, t.day);
  }

  /// The local time of a Notion date with a time
  /// ("2026-12-07T19:00:00.000+07:00"); null for a date alone.
  static DateTime? parseTime(Object? value) {
    if (value is! String || value.length <= 10) return null;
    return DateTime.tryParse(value)?.toLocal();
  }
}
