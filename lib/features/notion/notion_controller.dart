import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/clock.dart';
import '../../core/dates.dart';
import '../../data/kv_store.dart';
import '../../data/session_repository.dart';
import '../../data/token_store.dart';
import '../../domain/cycle_planner.dart';
import '../../domain/schedule.dart';
import '../../domain/session_run.dart';
import '../../domain/task.dart';
import '../../services/notion/notion_api.dart';
import '../../services/notion/notion_errors.dart';
import '../../services/notion/notion_http.dart';
import '../../theme/tokens.dart';
import '../tasks/tasks_controller.dart';
import 'focus_log.dart';
import 'notion_schema.dart';

/// The Schedule database this device is connected to.
@immutable
class NotionLink {
  const NotionLink({
    required this.sourceId,
    required this.name,
    required this.props,
    this.types = const [],
    this.notStarted = 'Not started',
    this.inProgress = 'In progress',
    this.done = 'Done',
    this.writeBack = true,
    this.warning,
    this.log,
    this.logSync = true,
  });

  final String sourceId;
  final String name;
  final NotionProps props;
  final List<NotionOption> types;
  final String notStarted;
  final String inProgress;
  final String done;

  /// Tick to-dos and set Status in Notion (Settings, on by default).
  final bool writeBack;

  /// The integration sees more than the Schedule (red warning).
  final String? warning;

  /// The Focus Log, once found (Phase 4).
  final LogLink? log;

  /// Send this device's sessions to the Focus Log and read the others'
  /// (Settings, on by default).
  final bool logSync;

  NotionLink copyWith({
    bool? writeBack,
    SchemaCheck? schema,
    String? warning,
    bool clearWarning = false,
    LogLink? log,
    bool clearLog = false,
    bool? logSync,
  }) => NotionLink(
    sourceId: sourceId,
    name: name,
    props: schema?.props ?? props,
    types: schema?.types ?? types,
    notStarted: schema?.notStarted ?? notStarted,
    inProgress: schema?.inProgress ?? inProgress,
    done: schema?.done ?? done,
    writeBack: writeBack ?? this.writeBack,
    warning: clearWarning ? null : warning ?? this.warning,
    log: clearLog ? null : log ?? this.log,
    logSync: logSync ?? this.logSync,
  );

  Map<String, Object?> toJson() => {
    'v': 1,
    'sourceId': sourceId,
    'name': name,
    'props': props.toJson(),
    'types': [for (final t in types) t.toJson()],
    'notStarted': notStarted,
    'inProgress': inProgress,
    'done': done,
    'writeBack': writeBack,
    'warning': warning,
    'log': log?.toJson(),
    'logSync': logSync,
  };

  static NotionLink? fromJson(Map<String, Object?>? json) {
    if (json == null || json['v'] != 1) return null;
    final sourceId = NotionApi.normalizeId(json['sourceId']);
    final name = json['name'];
    final props = NotionProps.fromJson(json['props']);
    if (sourceId == null || name is! String || props == null) return null;
    final types = json['types'];
    String text(String key, String fallback) =>
        json[key] is String ? json[key] as String : fallback;
    final warning = json['warning'];
    return NotionLink(
      sourceId: sourceId,
      name: name,
      props: props,
      types: [
        if (types is List)
          for (final t in types) ?NotionOption.fromJson(t),
      ],
      notStarted: text('notStarted', 'Not started'),
      inProgress: text('inProgress', 'In progress'),
      done: text('done', 'Done'),
      writeBack: json['writeBack'] != false,
      warning: warning is String ? warning : null,
      log: LogLink.fromJson(json['log']),
      logSync: json['logSync'] != false,
    );
  }
}

/// A line of the sync log.
@immutable
class NotionLogLine {
  const NotionLogLine(this.at, this.text, {this.ok = true});

  final DateTime at;
  final String text;
  final bool ok;

  Map<String, Object?> toJson() => {
    'at': at.millisecondsSinceEpoch,
    'text': text,
    'ok': ok,
  };

  static NotionLogLine? fromJson(Object? json) {
    if (json is! Map || json['at'] is! int || json['text'] is! String) {
      return null;
    }
    return NotionLogLine(
      DateTime.fromMillisecondsSinceEpoch(json['at'] as int, isUtc: true),
      json['text'] as String,
      ok: json['ok'] != false,
    );
  }
}

/// A write waiting to be sent to Notion (kept while offline).
@immutable
class NotionOp {
  const NotionOp(this.kind, this.pageId, {this.blockId});

  /// start: Status → In progress · tick: tick a to-do · done: Status → Done.
  final String kind;
  final String pageId;
  final String? blockId;

  String get key => '$kind:$pageId:${blockId ?? ''}';

  Map<String, Object?> toJson() => {
    'kind': kind,
    'pageId': pageId,
    'blockId': blockId,
  };

  static NotionOp? fromJson(Object? json) {
    if (json is! Map) return null;
    final kind = json['kind'];
    final pageId = NotionApi.normalizeId(json['pageId']);
    final blockId = NotionApi.normalizeId(json['blockId']);
    if (pageId == null || kind is! String) return null;
    if (!const {'start', 'tick', 'done'}.contains(kind)) return null;
    if (kind == 'tick' && blockId == null) return null;
    return NotionOp(kind, pageId, blockId: blockId);
  }
}

/// The result of checking a token, before anything is saved.
@immutable
class ConnectCheck {
  const ConnectCheck({
    this.sources = const [],
    this.chosen,
    this.schema,
    this.access,
    this.error,
    this.log,
  });

  final List<NotionSource> sources;
  final NotionSource? chosen;
  final SchemaCheck? schema;
  final AccessReport? access;

  /// The Focus Log, when the connection sees one (Phase 4).
  final LogCheck? log;
  final NotionException? error;

  /// Several databases and none is called Schedule: the user picks one.
  bool get mustChoose => error == null && chosen == null && sources.length > 1;

  bool get canConnect => chosen != null && (schema?.ok ?? false);
}

/// Today's study, from the cached Schedule.
@immutable
class TodayPlan {
  const TodayPlan({
    required this.day,
    this.today = const [],
    this.overdue = const [],
    this.upcoming = const [],
    this.goals = const [],
  });

  final DateTime day;
  final List<ScheduleEntry> today;

  /// Earlier days not done yet (last week).
  final List<ScheduleEntry> overdue;

  /// The next day with sessions, when today has none.
  final List<ScheduleEntry> upcoming;
  final List<ScheduleEntry> goals;

  bool get isEmpty =>
      today.isEmpty && overdue.isEmpty && upcoming.isEmpty && goals.isEmpty;
}

/// Connects this device to the Notion Schedule and keeps it in step
/// (PLAN 1–2): reads today's sessions, writes back ticks and Status.
///
/// Offline first: everything shown comes from the encrypted local copy;
/// the network is only used to refresh it and to send queued writes.
class NotionController extends ChangeNotifier
    with WidgetsBindingObserver
    implements RunListener {
  NotionController({
    required this._kv,
    required this._tokens,
    required this.tasks,
    required this._clock,
    this._sessions,
    int Function()? dayStartHour,
    NotionTransport Function()? transport,
    this._sleep,
    this.autoSync = true,
    this.syncDelay = Duration.zero,
  }) : _dayStartHour = dayStartHour ?? (() => 0),
       _transport = transport ?? NotionHttp.new {
    _load();
    if (autoSync) {
      WidgetsBinding.instance.addObserver(this);
      if (connected) {
        _startTimer();
        scheduleMicrotask(() => unawaited(sync()));
      }
    }
  }

  static const linkKey = 'notion.link';
  static const cacheKey = 'notion.cache';
  static const outboxKey = 'notion.outbox';
  static const logKey = 'notion.log';
  static const progressKey = 'notion.progress';
  static const tagMapKey = 'notion.tagMap';
  static const tagLinksKey = 'notion.tagLinks';
  static const splitsKey = 'notion.splits';
  static const logCursorKey = 'notion.logCursor';

  /// Sync every so often while the app is open, and on opening it when the
  /// last sync is older than [staleAfter].
  static const every = Duration(minutes: 15);
  static const staleAfter = Duration(minutes: 1);
  static const maxLog = 40;

  /// The days kept from the Schedule: two weeks back (to see what was
  /// planned in the calendar) and a month ahead.
  static const pastDays = 14, aheadDays = 30;

  /// To-dos read in each sync: of the days this close to today...
  static const todoDays = 7;

  /// ...and at most this many pages (the rest when their day is viewed).
  static const maxReads = 16;

  /// Focus Log rows sent in one sync (the rest soon after); a new device
  /// sends its whole history this way.
  static const maxSends = 120;

  /// How often to look for a Focus Log that is not there yet.
  static const lookForLogEvery = Duration(hours: 1);

  final TasksController tasks;
  final SessionRepository? _sessions;
  final KvStore _kv;
  final TokenStore _tokens;
  final Clock _clock;
  final int Function() _dayStartHour;
  final NotionTransport Function() _transport;
  final Future<void> Function(Duration)? _sleep;

  /// Off in tests: no timers, no sync on start.
  final bool autoSync;

  /// How long a sync asked for by the timer (a session started or ended,
  /// a block done) waits. The app waits a moment, so the request and its
  /// answer don't land in the middle of the Start or time's-up animation.
  final Duration syncDelay;

  NotionLink? _link;
  List<ScheduleEntry> _entries = const [];
  DateTime? _syncedAt;
  List<NotionOp> _outbox = [];
  List<NotionLogLine> _log = [];
  Map<String, Set<String>> _progress = {};
  Future<void>? _running;
  String? _problem;
  String? _logProblem;
  DateTime? _logLookedAt;
  Timer? _timer;
  Timer? _again;
  Timer? _soon;
  bool _disposed = false;

  /// Called when sessions came from the Focus Log (the timer's
  /// sessionsVersion: the pile, statistics and calendar update).
  VoidCallback? onSessionsChanged;

  NotionLink? get link => _link;
  bool get connected => _link != null;
  List<ScheduleEntry> get entries => _entries;
  DateTime? get syncedAt => _syncedAt;
  bool get syncing => _running != null;

  /// What went wrong last time (null when the last sync worked).
  String? get problem => _problem;

  /// What keeps the Focus Log from syncing (null when it works or is off).
  String? get logProblem => _logProblem;

  /// The Focus Log is found and this device syncs with it.
  bool get logLinked => (_link?.logSync ?? false) && _link?.log != null;

  /// Sessions of this device not in the Focus Log yet.
  int get logUnsent => _sessions?.unsentCount() ?? 0;
  List<NotionLogLine> get log => _log;

  /// Writes not sent yet.
  int get pending => _outbox.length;

  /// Blocks of [pageId] finished in Pomo (ticked in Notion or not yet).
  Set<String> doneIn(String pageId) => _progress[pageId] ?? const {};

  bool isDone(ScheduleEntry entry, ScheduleBlock block) =>
      block.checked || doneIn(entry.pageId).contains(block.key(entry.pageId));

  // Loading and saving ---------------------------------------------------------

  void _load() {
    _link = NotionLink.fromJson(_kv.getJson(linkKey));
    final cache = _kv.getJson(cacheKey);
    final entries = cache?['entries'];
    _entries = [
      if (entries is List)
        for (final e in entries) ?ScheduleEntry.fromJson(e),
    ];
    final at = cache?['syncedAt'];
    _syncedAt = at is int
        ? DateTime.fromMillisecondsSinceEpoch(at, isUtc: true)
        : null;
    final ops = _kv.getJson(outboxKey)?['ops'];
    _outbox = [
      if (ops is List)
        for (final o in ops) ?NotionOp.fromJson(o),
    ];
    final lines = _kv.getJson(logKey)?['lines'];
    _log = [
      if (lines is List)
        for (final l in lines) ?NotionLogLine.fromJson(l),
    ];
    final progress = _kv.getJson(progressKey);
    _progress = {
      if (progress != null)
        for (final MapEntry(:key, :value) in progress.entries)
          if (value is List) key: {...value.whereType<String>()},
    };
  }

  void _saveOutbox() => _put(outboxKey, {
    'ops': [for (final o in _outbox) o.toJson()],
  });

  void _saveProgress() => _put(progressKey, {
    for (final MapEntry(:key, :value) in _progress.entries) key: value.toList(),
  });

  void _saveCache() => _put(cacheKey, {
    'syncedAt': _syncedAt?.millisecondsSinceEpoch,
    'entries': [for (final e in _entries) e.toJson()],
  });

  void _addLog(String text, {bool ok = true}) {
    _log = [NotionLogLine(_clock.now(), text, ok: ok), ..._log];
    if (_log.length > maxLog) _log = _log.sublist(0, maxLog);
    _put(logKey, {
      'lines': [for (final l in _log) l.toJson()],
    });
  }

  /// Saves to the encrypted database (not after the app closed it).
  void _put(String key, Map<String, Object?> json) {
    if (!_disposed) _kv.setJson(key, json);
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  // Connecting -------------------------------------------------------------------

  /// The token to send, or null when [raw] is surely not a Notion token.
  ///
  /// Notion asks apps to treat tokens as opaque (no fixed prefix or
  /// length; older ones start with ntn_ or secret_), so this only catches
  /// mistakes before anything is sent: empty, too short, spaces inside, a
  /// link, or another service's key. A leading "Bearer " is dropped.
  static String? cleanToken(String raw) {
    var token = raw.trim();
    if (token.toLowerCase().startsWith('bearer ')) {
      token = token.substring(7).trim();
    }
    if (!_tokenShape.hasMatch(token)) return null;
    if (_pastedLink.hasMatch(token) || _otherKeys.hasMatch(token)) return null;
    return token;
  }

  static bool tokenLooksRight(String raw) => cleanToken(raw) != null;

  /// Printable, no spaces: also keeps it safe in an HTTP header.
  static final _tokenShape = RegExp(r'^[\x21-\x7E]{20,2048}$');

  /// A web address pasted by mistake (the app's own copy button copies
  /// the Developer portal's address).
  static final _pastedLink = RegExp(
    r'^[A-Za-z][\w+.-]*:/|notion\.(so|com|site)/',
  );

  /// Keys of other services, so they are never sent to Notion by mistake.
  static final _otherKeys = RegExp(
    r'^(gh[pousr]_|github_pat_|glpat-|sk-|sk_live_|xox[abpr]-|AKIA|AIza)',
  );

  NotionApi _api(String token) => NotionApi(
    _Guarded(_transport(), () => _disposed),
    token,
    sleep: _sleep,
    now: _clock.now,
  );

  /// Checks [token]: which databases it sees, whether one is the Schedule
  /// with the right columns, and whether it sees more than it should.
  /// Saves nothing.
  Future<ConnectCheck> check(String token, {String? sourceId}) async {
    final api = _api(cleanToken(token) ?? token.trim());
    try {
      final rawSources = await api.search('data_source');
      final all = [for (final s in rawSources) ?NotionSource.from(s)];
      // The Focus Log is never the Schedule.
      final sources = [
        for (final s in all)
          if (!FocusLog.isNamed(s.name)) s,
      ];
      NotionSource? chosen;
      if (sourceId != null) {
        chosen = sources.where((s) => s.id == sourceId).firstOrNull;
      } else {
        chosen =
            sources
                .where((s) => ScheduleText.key(s.name) == 'schedule')
                .firstOrNull ??
            (sources.length == 1 ? sources.single : null);
      }
      if (chosen == null) return ConnectCheck(sources: sources);
      final schema = SchemaCheck.of(await api.dataSource(chosen.id));
      final logSource = all
          .where((s) => s.id != chosen!.id && FocusLog.isNamed(s.name))
          .firstOrNull;
      final log = logSource == null
          ? null
          : LogCheck.of(await api.dataSource(logSource.id));
      final pages = await api.search('page');
      final access = AccessReport.of(
        sources: rawSources,
        pages: pages,
        chosen: chosen.id,
        log: logSource?.id,
      );
      return ConnectCheck(
        sources: sources,
        chosen: chosen,
        schema: schema,
        access: access,
        log: log,
      );
    } on NotionException catch (e) {
      return ConnectCheck(error: e);
    } on _Closed {
      return const ConnectCheck();
    } finally {
      api.close();
    }
  }

  /// Saves [token] in this device's secure storage and the checked
  /// database, then syncs.
  Future<void> connect(String token, ConnectCheck check) async {
    final chosen = check.chosen;
    final schema = check.schema;
    if (chosen == null || schema == null || !schema.ok) return;
    await _tokens.write(cleanToken(token) ?? token.trim());
    if (_disposed) return;
    final access = check.access;
    _link = NotionLink(
      sourceId: chosen.id,
      name: chosen.name,
      props: schema.props!,
      types: schema.types,
      notStarted: schema.notStarted,
      inProgress: schema.inProgress,
      done: schema.done,
      writeBack: _link?.writeBack ?? true,
      warning: access == null || access.clean ? null : access.summary,
      log: check.log?.link,
      logSync: _link?.logSync ?? true,
    );
    _logProblem = check.log == null || check.log!.ok
        ? null
        : check.log!.problems.join(' ');
    _logLookedAt = _clock.now();
    _put(linkKey, _link!.toJson());
    _problem = null;
    _addLog(
      'Đã kết nối “${chosen.name}”. ${access?.summary ?? ''}'.trim(),
      ok: access?.clean ?? true,
    );
    if (autoSync) _startTimer();
    _changed();
    await sync();
  }

  /// Forgets the token, the database and everything read from it. What
  /// was studied stays (it is in the app's own history).
  Future<void> disconnect() async {
    await _tokens.delete();
    _link = null;
    _entries = const [];
    _syncedAt = null;
    _outbox = [];
    _progress = {};
    _problem = null;
    _logProblem = null;
    _again?.cancel();
    for (final key in [
      linkKey,
      cacheKey,
      outboxKey,
      progressKey,
      logCursorKey,
    ]) {
      if (!_disposed) _kv.remove(key);
    }
    _addLog('Đã ngắt kết nối và xoá token trên máy này.');
    _timer?.cancel();
    _timer = null;
    _changed();
  }

  void setWriteBack(bool on) {
    final link = _link;
    if (link == null || link.writeBack == on) return;
    _link = link.copyWith(writeBack: on);
    _put(linkKey, _link!.toJson());
    if (!on && _outbox.isNotEmpty) {
      _outbox = [];
      _saveOutbox();
      _addLog('Đã tắt ghi ngược: bỏ các thay đổi chưa gửi.');
    }
    _changed();
  }

  /// Turns the Focus Log sync on or off on this device.
  void setLogSync(bool on) {
    final link = _link;
    if (link == null) return;
    _link = link.copyWith(logSync: on);
    _put(linkKey, _link!.toJson());
    if (!on) _logProblem = null;
    _changed();
    if (on) _syncSoon();
  }

  /// Sessions changed (the timer's sessionsVersion): sends them soon.
  void sessionsTouched() {
    if (!logLinked || logUnsent == 0) return;
    _syncSoon();
  }

  void _syncSoon() {
    if (!autoSync || !connected) return;
    _later();
  }

  /// One sync a moment from now, however many times it is asked for.
  void _later() {
    _soon ??= Timer(syncDelay, () {
      _soon = null;
      if (!_disposed) unawaited(sync());
    });
  }

  // Syncing ----------------------------------------------------------------------

  /// Sends queued writes, then reads the Schedule again, then the Focus
  /// Log. Only one runs at a time; asking again while one runs waits for
  /// it. [force] (the sync button): look for a missing Focus Log now.
  Future<void> sync({bool force = false}) {
    if (!connected) return Future.value();
    if (force && _running == null) _logLookedAt = null;
    return _running ??= _sync().whenComplete(() {
      _running = null;
      _changed();
    });
  }

  Future<void> _sync() async {
    _changed();
    final token = await _tokens.read();
    final link = _link;
    if (link == null || _disposed) return;
    if (token == null || token.isEmpty) {
      _problem = 'Máy này chưa có token Notion. Hãy kết nối lại.';
      _changed();
      return;
    }
    final api = _api(token);
    try {
      // 1. The columns must still be right, or nothing is read or written.
      final schema = SchemaCheck.of(await api.dataSource(link.sourceId));
      if (!schema.ok) {
        _problem = 'Cấu trúc Schedule đã đổi: ${schema.problems.join(' ')}';
        _addLog(
          'Dừng sync, không ghi gì. ${schema.problems.join(' ')}',
          ok: false,
        );
        return;
      }
      _link = link.copyWith(schema: schema);
      _put(linkKey, _link!.toJson());

      // 2. Queued writes.
      final wrote = await _flush(api, _link!);

      // 3. Today's sessions.
      final read = await _pull(api, _link!);
      _problem = null;

      // 4. The Focus Log: this device's sessions out, the others' in.
      final logged = await _syncLog(api);
      _addLog([read, ?wrote, ?logged].join(' '));
    } on NotionException catch (e) {
      _problem = e.message;
      _addLog('Sync lỗi: ${e.message}', ok: false);
    } on _Closed {
      // The app closed in the middle: nothing more to do.
    } finally {
      api.close();
    }
  }

  DateTime get _today => logicalDay(_clock.now().toLocal(), _dayStartHour());

  Future<String> _pull(NotionApi api, NotionLink link) async {
    final today = _today;
    final from = addDays(today, -pastDays), to = addDays(today, aheadDays);
    final pages = await api.query(
      link.sourceId,
      filter: {
        'or': [
          // Goals that started long ago, and unfinished sessions.
          {
            'property': link.props.status,
            'status': {'does_not_equal': link.done},
          },
          {
            'and': [
              {
                'property': link.props.date,
                'date': {'on_or_after': ScheduleText.dateKey(from)},
              },
              {
                'property': link.props.date,
                'date': {'on_or_before': ScheduleText.dateKey(to)},
              },
            ],
          },
        ],
      },
      sorts: [
        {'property': link.props.date, 'direction': 'ascending'},
      ],
      properties: link.props.all,
    );
    final kept = <ScheduleEntry>[];
    final old = {for (final e in _entries) e.pageId: e};
    for (final page in pages) {
      var entry = NotionPages.entry(page, link.props);
      if (entry == null) continue;
      final keep = entry.isGoal
          ? !entry.endDay!.isBefore(from) && !entry.day.isAfter(to)
          : !entry.day.isBefore(from) && !entry.day.isAfter(to);
      if (!keep) continue;
      // The to-dos read before: up to date when the page has not changed
      // since, else shown until they are read again.
      final before = old[entry.pageId];
      if (before != null && before.read != null) {
        entry = entry.copyWith(blocks: before.blocks, read: before.read);
      }
      kept.add(entry);
    }

    // Read the to-dos of the days around today, closest first; the next
    // day with sessions too (shown when today has none).
    final upcoming = kept
        .where((e) => !e.isGoal && e.day.isAfter(today))
        .map((e) => e.day)
        .fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);
    int distance(ScheduleEntry e) => e.day.difference(today).inDays.abs();
    final wanted = [
      for (final e in kept)
        if (!e.isGoal &&
            !e.todosRead &&
            (distance(e) <= todoDays ||
                (upcoming != null && isSameDay(e.day, upcoming))))
          e,
    ]..sort((a, b) => distance(a).compareTo(distance(b)));
    final previous = _entries;
    _entries = kept;
    final int read;
    try {
      read = await _readTodos(api, wanted.take(maxReads));
    } on Object {
      _entries = previous;
      rethrow;
    }
    _syncedAt = _clock.now().toUtc();
    _saveCache();
    final pageIds = {for (final e in _entries) e.pageId};
    _progress.removeWhere((pageId, _) => !pageIds.contains(pageId));
    _saveProgress();
    _ensureTags();
    final sessions = kept.where((e) => !e.isGoal).length;
    return 'Đã đọc $sessions buổi${read > 0 ? ' ($read trang mới)' : ''}.';
  }

  /// Reads the to-dos of [wanted] into [_entries]. Returns how many pages
  /// were read.
  Future<int> _readTodos(NotionApi api, Iterable<ScheduleEntry> wanted) async {
    var read = 0;
    for (final e in wanted.toList()) {
      final blocks = NotionPages.todos(await api.children(e.pageId));
      read++;
      _entries = [
        for (final x in _entries)
          x.pageId == e.pageId ? x.copyWith(blocks: blocks, read: x.edited) : x,
      ];
    }
    return read;
  }

  /// Reads the to-dos of the sessions on [days] not read yet (the calendar
  /// asks when it shows days further away). Waits for a sync that runs.
  Future<void> readDays(Iterable<DateTime> days) async {
    if (!connected) return;
    final running = _running;
    if (running != null) await running;
    List<ScheduleEntry> missing() => [
      for (final e in _entries)
        if (!e.isGoal && !e.todosRead && days.any((d) => isSameDay(d, e.day)))
          e,
    ];
    if (missing().isEmpty || _running != null) return;
    _running = _readDays(missing()).whenComplete(() {
      _running = null;
      _changed();
    });
    return _running;
  }

  Future<void> _readDays(List<ScheduleEntry> wanted) async {
    _changed();
    final token = await _tokens.read();
    if (token == null || token.isEmpty || _link == null || _disposed) return;
    final api = _api(token);
    try {
      final read = await _readTodos(api, wanted.take(maxReads));
      _saveCache();
      _ensureTags();
      if (read > 0) _addLog('Đã đọc to-do của $read buổi (lịch).');
    } on NotionException catch (e) {
      // Offline...: the calendar shows the rows without their to-dos.
      _addLog('Không đọc được to-do: ${e.message}', ok: false);
    } on _Closed {
      // The app closed in the middle.
    } finally {
      api.close();
    }
  }

  // Focus Log (Phase 4) ---------------------------------------------------------

  /// Reads the rows changed since last time into the local history, then
  /// sends the sessions changed here. Returns a line for the sync log, or
  /// null when there was nothing to say.
  Future<String?> _syncLog(NotionApi api) async {
    final sessions = _sessions;
    var link = _link!;
    if (sessions == null || !link.logSync) return null;
    try {
      var log = link.log;
      if (log == null) {
        final looked = _logLookedAt;
        if (looked != null &&
            _clock.now().difference(looked) < lookForLogEvery) {
          return null;
        }
        _logLookedAt = _clock.now();
        final found = [
          for (final s in await api.search('data_source'))
            ?NotionSource.from(s),
        ].where((s) => s.id != link.sourceId && FocusLog.isNamed(s.name));
        if (found.isEmpty) {
          _logProblem =
              'Connection chưa thấy database “${FocusLog.name}”. Thêm nó '
              'trong Content access của connection.';
          return null;
        }
        log = LogLink(sourceId: found.first.id, propertyIds: const []);
      }

      // The columns must still be right, or nothing is read or written.
      final check = LogCheck.of(await api.dataSource(log.sourceId));
      if (!check.ok) {
        _logProblem = check.problems.join(' ');
        return 'Focus Log: dừng, ${check.problems.first}';
      }
      log = check.link!;
      if (log != link.log) {
        link = link.copyWith(log: log);
        _link = link;
        _put(linkKey, link.toJson());
      }

      // 1. Rows changed since last time (all of them the first time).
      final saved = _kv.getJson(logCursorKey);
      final cursor = saved?['source'] == log.sourceId && saved?['at'] is String
          ? saved!['at'] as String
          : null;
      final rows = await api.query(
        log.sourceId,
        filter: cursor == null
            ? null
            : {
                'timestamp': 'last_edited_time',
                'last_edited_time': {'on_or_after': cursor},
              },
        sorts: [
          {'timestamp': 'last_edited_time', 'direction': 'ascending'},
        ],
        properties: log.propertyIds,
        maxPages: 50,
      );
      // The last edit of each session wins (a row sent twice by mistake
      // counts once).
      final latest = <String, LogRow>{};
      var newest = cursor;
      for (final page in rows) {
        final row = LogRows.read(page, taskIdFor: _taskIdFor);
        if (row == null) continue;
        final id = row.session.id;
        final before = latest[id];
        if (before == null || row.edited.compareTo(before.edited) >= 0) {
          latest[id] = row;
        }
        if (newest == null || row.edited.compareTo(newest) > 0) {
          newest = row.edited;
        }
      }
      var received = 0;
      for (final row in latest.values) {
        if (sessions.applyRemote(
          row.session,
          deleted: row.deleted,
          logPage: row.pageId,
          same: LogRows.same,
        )) {
          received++;
        }
      }
      if (newest != null) {
        _put(logCursorKey, {'source': log.sourceId, 'at': newest});
      }
      if (received > 0) onSessionsChanged?.call();

      // 2. This device's changes.
      var sent = 0;
      for (final u in sessions.unsent(limit: maxSends)) {
        var page = u.logPage;
        if (page == null && u.deleted) {
          // Deleted before it was ever sent.
          sessions.markSent(
            u.session.id,
            logPage: null,
            updatedAt: u.updatedAt,
          );
          continue;
        }
        final properties = LogRows.properties(u.session, deleted: u.deleted);
        if (page != null) {
          try {
            await api.updateRow(page, properties);
          } on NotionException catch (e) {
            // The row was deleted or moved in Notion: write a new one.
            if (e.temporary || e.kind == NotionErrorKind.unauthorized) {
              rethrow;
            }
            page = null;
          }
        }
        page ??= NotionApi.normalizeId(
          (await api.createRow(log.sourceId, properties))['id'],
        );
        sessions.markSent(u.session.id, logPage: page, updatedAt: u.updatedAt);
        sent++;
      }
      _logProblem = null;
      if (sessions.unsentCount() > 0 && autoSync) {
        _again?.cancel();
        _again = Timer(const Duration(seconds: 30), () => unawaited(sync()));
      }
      if (received == 0 && sent == 0) return null;
      final parts = [
        if (received > 0) 'nhận $received phiên',
        if (sent > 0) 'gửi $sent phiên',
      ];
      return 'Focus Log: ${parts.join(', ')}.';
    } on NotionException catch (e) {
      if (e.temporary || e.kind == NotionErrorKind.unauthorized) rethrow;
      _logProblem = e.kind == NotionErrorKind.noAccess
          ? 'Connection chưa được ghi vào Focus Log: bật Insert content '
                'trong Configuration và thêm Focus Log trong Content access.'
          : 'Focus Log lỗi: ${e.message}';
      return 'Focus Log: ${_logProblem!}';
    }
  }

  /// This device's tag called [name] (each device has its own tag ids).
  String? _taskIdFor(String name) {
    final key = ScheduleText.key(name);
    return tasks.tasks
        .where((t) => ScheduleText.key(t.name) == key)
        .firstOrNull
        ?.id;
  }

  /// Sends queued writes in order. Stops at the first one that may work
  /// later (offline...), keeping it and the rest.
  Future<String?> _flush(NotionApi api, NotionLink link) async {
    if (_outbox.isEmpty) return null;
    if (!link.writeBack) {
      _outbox = [];
      _saveOutbox();
      return null;
    }
    var sent = 0;
    while (_outbox.isNotEmpty) {
      final op = _outbox.first;
      try {
        if (await _send(api, link, op)) sent++;
      } on NotionException catch (e) {
        if (e.temporary || e.kind == NotionErrorKind.unauthorized) rethrow;
        _addLog('Không ghi được (${_what(op)}): ${e.message}', ok: false);
      } on OutsideSchedule {
        _addLog(
          'Bỏ qua (${_what(op)}): trang không thuộc Schedule.',
          ok: false,
        );
      }
      _outbox.removeAt(0);
      _saveOutbox();
    }
    return sent == 0 ? null : 'Đã ghi $sent thay đổi lên Notion.';
  }

  String _what(NotionOp op) {
    final title =
        _entries.where((e) => e.pageId == op.pageId).firstOrNull?.title ??
        'một buổi';
    return switch (op.kind) {
      'start' => '“$title” sang In progress',
      'tick' => 'tick block của “$title”',
      _ => '“$title” sang Done',
    };
  }

  /// One queued write, after checking it is still right to send. Returns
  /// whether something was written.
  Future<bool> _send(NotionApi api, NotionLink link, NotionOp op) async {
    Future<String?> status() async => NotionPages.statusOf(
      await api.page(op.pageId, properties: [link.props.status]),
      link.sourceId,
      link.props.status,
    );
    switch (op.kind) {
      case 'start':
        final now = await status();
        if (now != null &&
            ScheduleText.key(now) != ScheduleText.key(link.notStarted)) {
          return false;
        }
        await api.setStatus(op.pageId, link.props.status, link.inProgress);
        _addLog('Đã ghi ${_what(op)}.');
        return true;
      case 'tick':
        final block = await api.block(op.blockId!);
        final parent = block['parent'];
        final todo = block['to_do'];
        if (block['type'] != 'to_do' ||
            todo is! Map ||
            parent is! Map ||
            NotionApi.normalizeId(parent['page_id']) != op.pageId) {
          throw const OutsideSchedule();
        }
        await status(); // the page must be a row of the Schedule
        if (todo['checked'] == true) return false;
        await api.tick(op.blockId!);
        _addLog('Đã ${_what(op)}.');
        return true;
      default:
        final now = await status();
        if (now != null &&
            ScheduleText.key(now) == ScheduleText.key(link.done)) {
          return false;
        }
        final left = NotionPages.todos(await api.children(op.pageId))
            .where((b) => !b.checked)
            .length;
        if (left > 0) {
          _addLog(
            'Chưa đổi Done: “${_what(op)}” còn $left to-do chưa tick.',
            ok: false,
          );
          return false;
        }
        await api.setStatus(op.pageId, link.props.status, link.done);
        _addLog('Đã ghi ${_what(op)}.');
        return true;
    }
  }

  void _queue(NotionOp op) {
    if (!(_link?.writeBack ?? false)) return;
    if (_outbox.any((o) => o.key == op.key)) return;
    _outbox = [..._outbox, op];
    _saveOutbox();
  }

  void _flushSoon() {
    if (!autoSync || _outbox.isEmpty) return;
    _later();
  }

  // The timer's study sessions ------------------------------------------------

  @override
  void runStarted(SessionRun run) {
    for (final pageId in {for (final b in run.blocks) b.pageId}) {
      _queue(NotionOp('start', pageId));
    }
    _flushSoon();
    _changed();
  }

  @override
  void blockDone(SessionRun run, int index) {
    final block = run.blocks[index];
    final done = {...doneIn(block.pageId), block.blockKey};
    _progress[block.pageId] = done;
    _saveProgress();
    if (block.blockId != null) {
      _queue(NotionOp('tick', block.pageId, blockId: block.blockId));
    }
    final entry = _entries.where((e) => e.pageId == block.pageId).firstOrNull;
    if (entry != null &&
        entry.openBlocks.every((b) => done.contains(b.key(entry.pageId)))) {
      _queue(NotionOp('done', block.pageId));
    }
    _flushSoon();
    _changed();
  }

  // Today ------------------------------------------------------------------------

  TodayPlan today() {
    final day = _today;
    final sessions = _entries.where((e) => !e.isGoal).toList();
    final todays = [
      for (final e in sessions)
        if (isSameDay(e.day, day)) e,
    ];
    final weekAgo = addDays(day, -7);
    final overdue = [
      for (final e in sessions)
        if (e.day.isBefore(day) && !e.day.isBefore(weekAgo) && !_isFinished(e))
          e,
    ];
    var upcoming = <ScheduleEntry>[];
    if (todays.isEmpty) {
      final later = sessions.where((e) => e.day.isAfter(day)).toList();
      if (later.isNotEmpty) {
        final first = later
            .map((e) => e.day)
            .reduce((a, b) => b.isBefore(a) ? b : a);
        upcoming = [
          for (final e in later)
            if (isSameDay(e.day, first)) e,
        ];
      }
    }
    return TodayPlan(
      day: day,
      today: todays,
      overdue: overdue,
      upcoming: upcoming,
      goals: [
        for (final e in _entries)
          if (e.isGoal) e,
      ],
    );
  }

  bool _isFinished(ScheduleEntry e) {
    final done = _link?.done;
    if (done != null &&
        e.status != null &&
        ScheduleText.key(e.status!) == ScheduleText.key(done)) {
      return true;
    }
    return e.openBlocks.every((b) => isDone(e, b));
  }

  /// All blocks of [e] done (here or in Notion).
  bool finished(ScheduleEntry e) => _isFinished(e);

  // Tags and splits ------------------------------------------------------------

  Map<String, String> _stringMap(String key) {
    final json = _kv.getJson(key);
    return {
      if (json != null)
        for (final MapEntry(:key, :value) in json.entries)
          if (value is String) key: value,
    };
  }

  PomoTask? _active(String? id) =>
      id != null && tasks.isActive(id) ? tasks.byId(id) : null;

  /// The Task type option block [b] of [e] belongs to, or null.
  String? optionFor(ScheduleEntry e, ScheduleBlock b) {
    final names = [
      for (final t in _link?.types ?? const <NotionOption>[]) t.name,
    ];
    return ScheduleText.matchType(b.name, names.isEmpty ? e.types : names) ??
        (e.types.length == 1 ? e.types.single : null);
  }

  /// The Pomo task (tag) block [b] runs as; null when the app must ask.
  PomoTask? tagFor(ScheduleEntry e, ScheduleBlock b) {
    final remembered = _active(_stringMap(tagMapKey)[ScheduleText.key(b.name)]);
    if (remembered != null) return remembered;
    final option = optionFor(e, b);
    return option == null ? null : _taskForOption(option);
  }

  /// Remembers the user's answer for blocks called [blockName].
  void rememberTag(String blockName, PomoTask task) {
    final map = _stringMap(tagMapKey)..[ScheduleText.key(blockName)] = task.id;
    _put(tagMapKey, map);
    _changed();
  }

  PomoTask? _taskForOption(String option) {
    final linked = _active(_stringMap(tagLinksKey)[option]);
    if (linked != null) return linked;
    final key = ScheduleText.key(option);
    return tasks.tasks
        .where((t) => ScheduleText.key(t.name) == key)
        .firstOrNull;
  }

  /// Makes sure each Task type used by the cached sessions has a Pomo tag,
  /// colored like in Notion.
  void _ensureTags() {
    final used = <String>{
      for (final e in _entries) ...e.types,
      for (final e in _entries)
        for (final b in e.blocks) ?optionFor(e, b),
    };
    final links = _stringMap(tagLinksKey);
    var changed = false;
    for (final option in used) {
      var task = _taskForOption(option);
      if (task == null) {
        final name = ScheduleText.plain(option);
        if (name.isEmpty) continue;
        final color = _link?.types
            .where((t) => t.name == option)
            .firstOrNull
            ?.color;
        final k = ScheduleText.key(name);
        task = tasks.create(
          PomoTask(
            id: '',
            name: name,
            colorValue: colorFor(color, tasks.tasks),
            cycles: 1,
            examMode:
                k.contains('mock') ||
                k.contains('exam') ||
                k.contains('thi thu'),
          ),
        );
      }
      if (links[option] != task.id) {
        links[option] = task.id;
        changed = true;
      }
    }
    if (changed) _put(tagLinksKey, links);
  }

  /// Pomo's tag color for a Notion color: the closest one no other tag
  /// uses yet (else the closest).
  static int colorFor(String? notionColor, List<PomoTask> existing) {
    const p = PomoTokens.tagPalette;
    final near = switch (notionColor) {
      'orange' => [p[0], p[7]],
      'yellow' => [p[1], p[3]],
      'green' => [p[5], p[4], p[2]],
      'blue' => [p[11], p[6]],
      'purple' => [p[9], p[8]],
      'pink' => [p[10], p[8]],
      'red' => [p[12], p[7]],
      'brown' => [p[7], p[0]],
      _ => p,
    };
    final used = {for (final t in existing) t.colorValue};
    return near
        .firstWhere(
          (c) => !used.contains(c.toARGB32()),
          orElse: () => near.first,
        )
        .toARGB32();
  }

  /// How block [b] can be split, best first. Without a duration: one cycle
  /// of the tag's usual length (shown with ⚠️).
  List<SplitOption> splitsFor(ScheduleBlock b, PomoTask tag) {
    final minutes = b.minutes;
    if (minutes == null) {
      return [
        SplitOption(
          cycles: 1,
          focusMinutes: tag.focusMinutes,
          breakMinutes: tag.shortBreakMinutes,
          recommended: true,
        ),
      ];
    }
    return CyclePlanner.suggest(
      minMinutes: minutes.$1,
      maxMinutes: minutes.$2,
      preferred: tag.focusMinutes.clamp(
        CyclePlanner.minCycle,
        CyclePlanner.maxCycle,
      ),
      shortBreak: tag.shortBreakMinutes,
      examMode: tag.examMode,
    );
  }

  /// The split used unless the user picks another: the one chosen last
  /// time for blocks with this name, else the recommended one.
  SplitOption splitFor(ScheduleBlock b, PomoTask tag) {
    final options = splitsFor(b, tag);
    final saved = _kv.getJson(splitsKey)?[ScheduleText.key(b.name)];
    if (saved is Map) {
      for (final o in options) {
        if (o.cycles == saved['c'] && o.focusMinutes == saved['f']) return o;
      }
    }
    return options.first;
  }

  void rememberSplit(ScheduleBlock b, SplitOption option) {
    final json = _kv.getJson(splitsKey) ?? {};
    json[ScheduleText.key(b.name)] = {
      'c': option.cycles,
      'f': option.focusMinutes,
    };
    _put(splitsKey, json);
  }

  /// The timer's plan for [blocks] of [e]; null when a block has no tag
  /// yet. [choices]: splits picked on screen, by block key.
  SessionRun? plan(
    ScheduleEntry e,
    List<ScheduleBlock> blocks, {
    Map<String, SplitOption> choices = const {},
  }) {
    final run = <RunBlock>[];
    for (final b in blocks) {
      final tag = tagFor(e, b);
      if (tag == null) return null;
      final split = choices[b.key(e.pageId)] ?? splitFor(b, tag);
      run.add(
        RunBlock(
          pageId: e.pageId,
          blockId: b.id,
          blockKey: b.key(e.pageId),
          label: b.name,
          taskId: tag.id,
          focusMinutes: split.focusMinutes,
          cycles: split.cycles,
          breakMinutes: split.breakMinutes,
          exam: tag.examMode,
        ),
      );
    }
    return run.isEmpty ? null : SessionRun.fitted(e.title, run);
  }

  // Timers and lifecycle ---------------------------------------------------------

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(every, (_) => unawaited(sync()));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !connected) return;
    final last = _syncedAt;
    if (last == null ||
        _clock.now().difference(last) > staleAfter ||
        _outbox.isNotEmpty) {
      unawaited(sync());
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _again?.cancel();
    _soon?.cancel();
    if (autoSync) WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

/// The app closed while a request was out.
class _Closed implements Exception {
  const _Closed();
}

/// Stops a sync that is still running when the app closes, so nothing is
/// written to a closed database.
class _Guarded implements NotionTransport {
  _Guarded(this._inner, this._closed);

  final NotionTransport _inner;
  final bool Function() _closed;

  @override
  Future<NotionResponse> send(
    String method,
    String path, {
    required String token,
    Map<String, List<String>>? query,
    Map<String, Object?>? body,
  }) async {
    if (_closed()) throw const _Closed();
    final response = await _inner.send(
      method,
      path,
      token: token,
      query: query,
      body: body,
    );
    if (_closed()) throw const _Closed();
    return response;
  }

  @override
  void close() => _inner.close();
}
