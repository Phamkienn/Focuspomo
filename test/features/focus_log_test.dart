import 'package:flutter_test/flutter_test.dart';
import 'package:pomo/app_services.dart';
import 'package:pomo/core/clock.dart';
import 'package:pomo/domain/focus_session.dart';
import 'package:pomo/features/notion/focus_log.dart';
import 'package:pomo/services/app_blocker.dart';
import 'package:pomo/services/notion/notion_http.dart';

import '../support/fake_focus_log.dart';
import '../support/fake_notion.dart';
import '../support/fake_schedule.dart';
import '../support/test_app.dart';

// Phase 4: one made-up Notion shared by two devices.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeNotion notion;
  late FakeSchedule schedule;
  late FakeFocusLog log;
  late FakeClock clock;
  var n = 0;

  setUp(() {
    notion = FakeNotion();
    schedule = FakeSchedule(
      notion,
    )..add('W1 · Practice', DateTime(2026, 12, 7), todos: ['Reading (20 min)']);
    log = FakeFocusLog(schedule);
    clock = FakeClock(DateTime(2026, 12, 7, 8));
    n = 0;
  });

  Future<AppServices> device(String name) async {
    final d = TestDevice(
      platform: name == 'ios' ? BlockerPlatform.none : BlockerPlatform.android,
      notion: notion,
      name: name,
    );
    final app = await d.open(clock: clock);
    addTearDown(app.dispose);
    return app;
  }

  Future<void> connect(AppServices app) async {
    final check = await app.notion.check(FakeSchedule.token);
    expect(check.log?.ok, isTrue);
    expect(check.access?.clean, isTrue, reason: 'the Focus Log is expected');
    await app.notion.connect(FakeSchedule.token, check);
  }

  /// A finished session of the first tag, [minutes] long, done [ago].
  FocusSession studied(
    AppServices app, {
    int minutes = 25,
    Duration ago = const Duration(hours: 1),
    SessionResult result = SessionResult.completed,
  }) {
    final task = app.tasks.tasks.first;
    final end = clock.now().toUtc().subtract(ago);
    final s = FocusSession(
      id: 'sess${(n++).toString().padLeft(4, '0')}${app.device}',
      taskId: task.id,
      taskName: task.name,
      taskColor: task.colorValue,
      start: end.subtract(Duration(minutes: minutes, seconds: 7)),
      end: end,
      plannedSeconds: minutes * 60,
      focusedSeconds: minutes * 60 - 13,
      result: result,
      cycle: 2,
      totalCycles: 4,
      device: app.device,
      pauses: 1,
      pausedSeconds: 7,
    );
    app.sessions.add(s);
    app.timer.sessionsVersion.value++;
    return s;
  }

  List<FocusSession> history(AppServices app) =>
      app.sessions.between(DateTime.utc(2026, 1, 1), DateTime.utc(2027, 1, 1));

  int creates() => [
    for (final r in notion.sent)
      if (r.method == 'POST' && r.path == 'pages') r,
  ].length;

  group('rows', () {
    test('a session goes into a row and comes back the same', () {
      final s = FocusSession(
        id: 'abc123def456',
        taskId: 'local-tag',
        taskName: 'Reading',
        taskColor: 0xFF3D8BFD,
        start: DateTime.utc(2026, 12, 7, 1, 2, 3),
        end: DateTime.utc(2026, 12, 7, 1, 30, 10),
        plannedSeconds: 1500,
        focusedSeconds: 1499,
        result: SessionResult.stopped,
        cycle: 2,
        totalCycles: 3,
        device: 'android',
        pauses: 1,
        pausedSeconds: 125,
      );
      final body = LogRows.create(FakeFocusLog.sourceId, s);
      expect(LogRows.allowed(body, create: true), isTrue);
      expect(LogRows.allowed(body, create: false), isTrue);
      final row = FakeLogRow('1' * 32, '2026-12-07T01:31:00.000Z')
        ..set(body['properties']! as Map, FocusLog.columns);
      final back = LogRows.read(row.json(), taskIdFor: (_) => 'my-tag')!;
      expect(back.session, s.copyWithTaskId('my-tag'));
      expect(back.deleted, isFalse);
      expect(back.pageId, '1' * 32);

      final gone = FakeLogRow('2' * 32, 'x')
        ..set(LogRows.properties(s, deleted: true), FocusLog.columns);
      expect(LogRows.read(gone.json())!.deleted, isTrue);
    });

    test('rows that do not look right are left out', () {
      Map<String, Object?> page(void Function(FakeLogRow) change) {
        final row = FakeLogRow('3' * 32, 'x')
          ..set(
            LogRows.properties(
              FocusSession(
                id: 'abc123def456',
                taskId: null,
                taskName: 'Reading',
                taskColor: 0xFF3D8BFD,
                start: DateTime.utc(2026, 12, 7, 1),
                end: DateTime.utc(2026, 12, 7, 1, 25),
                plannedSeconds: 1500,
                focusedSeconds: 1500,
                result: SessionResult.completed,
                cycle: 1,
                totalCycles: 1,
                device: 'ios',
              ),
            ),
            FocusLog.columns,
          );
        change(row);
        return row.json();
      }

      void put(FakeLogRow r, String name, Object? value) =>
          r.set({name: value}, FocusLog.columns);
      Map<String, Object?> text(String s) => {
        'rich_text': [
          {
            'text': {'content': s},
          },
        ],
      };

      expect(LogRows.read(page((_) {})), isNotNull);
      for (final bad in <void Function(FakeLogRow)>[
        (r) => put(r, 'Pomo ID', text('')),
        (r) => put(r, 'Pomo ID', text('../../etc')),
        (r) => put(r, 'Result', {
          'select': {'name': 'Maybe'},
        }),
        (r) => put(r, 'Focus (min)', {'number': -3}),
        (r) => put(r, 'Focus (min)', {'number': 99999}),
        (r) => put(r, 'Time', {
          'date': {'start': '2026-12-07'},
        }),
        (r) => put(r, 'Time', {
          'date': {
            'start': '2026-12-07T02:00:00.000Z',
            'end': '2026-12-07T01:00:00.000Z',
          },
        }),
      ]) {
        expect(LogRows.read(page(bad)), isNull);
      }
    });

    test('the transport lets only Focus Log rows through', () {
      final props = LogRows.properties(
        FocusSession(
          id: 'abc123def456',
          taskId: null,
          taskName: 'Reading',
          taskColor: 0xFF3D8BFD,
          start: DateTime.utc(2026, 12, 7, 1),
          end: DateTime.utc(2026, 12, 7, 1, 25),
          plannedSeconds: 1500,
          focusedSeconds: 1500,
          result: SessionResult.completed,
          cycle: 1,
          totalCycles: 1,
          device: 'ios',
        ),
      );
      final parent = {
        'type': 'data_source_id',
        'data_source_id': FakeFocusLog.sourceId,
      };
      bool create(Map<String, Object?> body) =>
          NotionHttp.allowedWrite('POST', 'pages', body);
      bool update(Map<String, Object?> body) =>
          NotionHttp.allowedWrite('PATCH', 'pages/${'4' * 32}', body);

      expect(create({'parent': parent, 'properties': props}), isTrue);
      expect(update({'properties': props}), isTrue);
      final noId = Map.of(props)..remove('Pomo ID');
      for (final bad in [
        {'parent': parent, 'properties': noId},
        {
          'parent': parent,
          'properties': {...props, 'Status': props['Result']},
        },
        {'parent': parent, 'properties': props, 'children': <Object?>[]},
        {
          'parent': {'type': 'page_id', 'page_id': '5' * 32},
          'properties': props,
        },
        {
          'parent': {...parent, 'database_id': '5' * 32},
          'properties': props,
        },
        {'properties': props},
      ]) {
        expect(create(bad), isFalse, reason: '$bad');
      }
      for (final bad in [
        {'properties': noId},
        {'properties': props, 'in_trash': true},
        {'properties': props, 'icon': null},
        {
          'properties': {
            ...props,
            'Time': {
              'date': {'start': 'x'},
              'extra': 1,
            },
          },
        },
        {
          'properties': {
            ...props,
            'Session': {'people': <Object?>[]},
          },
        },
      ]) {
        expect(update(bad), isFalse, reason: '$bad');
      }
    });
  });

  group('two devices', () {
    test('a session studied on one shows on the other', () async {
      final samsung = await device('android');
      final ipad = await device('ios');
      // Studied before Notion was connected: the history goes up once.
      final before = studied(samsung, ago: const Duration(days: 2));
      await connect(samsung);
      expect(log.live, hasLength(1));
      expect(log.row(before.id)!.text('Session'), before.taskName);
      expect(samsung.notion.logLinked, isTrue);
      expect(samsung.notion.logUnsent, 0);

      final now = studied(samsung);
      await samsung.notion.sync();
      expect(log.live, hasLength(2));
      expect(log.row(now.id)!.value('Device'), {'name': 'Android'});

      var version = ipad.timer.sessionsVersion.value;
      await connect(ipad);
      expect(ipad.timer.sessionsVersion.value, greaterThan(version));
      final seen = {for (final s in history(ipad)) s.id: s};
      expect(seen.keys, containsAll([before.id, now.id]));
      // The same session, under the iPad's own tag of that name (Notion
      // kept its times to the minute).
      final mine = ipad.tasks.tasks.firstWhere((t) => t.name == now.taskName);
      final copy = seen[now.id]!;
      expect(copy.taskId, mine.id);
      expect(LogRows.same(copy, now), isTrue);
      expect(copy.focusedSeconds, now.focusedSeconds);
      expect(copy.pausedSeconds, now.pausedSeconds);
      expect(
        now.start.difference(copy.start).inSeconds,
        inInclusiveRange(0, 59),
      );
      expect(ipad.notion.logUnsent, 0, reason: 'nothing to send back');
      // Its own rows came back without their seconds: nothing changes here.
      expect(samsung.sessions.byId(now.id), now);
      version = samsung.timer.sessionsVersion.value;
      await samsung.notion.sync();
      expect(samsung.timer.sessionsVersion.value, version);
      expect(samsung.notion.log.first.text, isNot(contains('nhận')));

      // And the other way.
      final there = studied(ipad, minutes: 50);
      version = samsung.timer.sessionsVersion.value;
      await ipad.notion.sync();
      await samsung.notion.sync();
      expect(samsung.timer.sessionsVersion.value, greaterThan(version));
      expect(history(samsung).map((s) => s.id), contains(there.id));
      expect(
        samsung.sessions.focusedSecondsBetween(
          DateTime.utc(2026, 1, 1),
          DateTime.utc(2027, 1, 1),
        ),
        ipad.sessions.focusedSecondsBetween(
          DateTime.utc(2026, 1, 1),
          DateTime.utc(2027, 1, 1),
        ),
      );

      // Nothing is sent twice.
      final rows = creates();
      await samsung.notion.sync();
      await ipad.notion.sync();
      expect(creates(), rows);
      expect(log.live, hasLength(3));
      expect(notion.sent.every(FakeSchedule.allowed), isTrue);
    });

    test('changes and deletions travel too', () async {
      final samsung = await device('android');
      final ipad = await device('ios');
      await connect(samsung);
      await connect(ipad);
      final s = studied(samsung);
      await samsung.notion.sync();
      await ipad.notion.sync();
      expect(ipad.sessions.byId(s.id), isNotNull);

      // Shortened on the iPad (the calendar's edit).
      final shorter = ipad.sessions.byId(s.id)!.copyWith(focusedSeconds: 600);
      ipad.sessions.update(shorter);
      await ipad.notion.sync();
      expect(log.row(s.id)!.value('Focus (min)'), 10);
      await samsung.notion.sync();
      expect(samsung.sessions.byId(s.id)!.focusedSeconds, 600);

      // Deleted on the Samsung: a "Deleted" row, gone on the iPad.
      samsung.sessions.delete(s.id);
      await samsung.notion.sync();
      expect(log.row(s.id)!.value('Result'), {'name': 'Deleted'});
      await ipad.notion.sync();
      expect(ipad.sessions.byId(s.id), isNull);
    });

    test('a change not sent yet wins over the Focus Log', () async {
      final samsung = await device('android');
      final ipad = await device('ios');
      await connect(samsung);
      await connect(ipad);
      final s = studied(samsung);
      await samsung.notion.sync();
      await ipad.notion.sync();

      // Both change it; the iPad has not sent its change yet.
      samsung.sessions.update(
        samsung.sessions.byId(s.id)!.copyWith(focusedSeconds: 300),
      );
      await samsung.notion.sync();
      ipad.sessions.update(
        ipad.sessions.byId(s.id)!.copyWith(focusedSeconds: 900),
      );
      await ipad.notion.sync();
      expect(ipad.sessions.byId(s.id)!.focusedSeconds, 900);
      expect(log.row(s.id)!.value('Focus (min)'), 15);
      await samsung.notion.sync();
      expect(samsung.sessions.byId(s.id)!.focusedSeconds, 900);
    });

    test('a row deleted in Notion is written again', () async {
      final samsung = await device('android');
      await connect(samsung);
      final s = studied(samsung);
      await samsung.notion.sync();
      log.row(s.id)!.trashed = true;
      samsung.sessions.update(
        samsung.sessions.byId(s.id)!.copyWith(focusedSeconds: 1200),
      );
      await samsung.notion.sync();
      expect(log.row(s.id)!.value('Focus (min)'), 20);
      expect(samsung.notion.logProblem, isNull);
    });
  });

  group('when it cannot sync', () {
    test(
      'without Insert content, it says what to do and keeps the sessions',
      () async {
        final samsung = await device('android');
        log.canInsert = false;
        studied(samsung);
        await connect(samsung);
        expect(samsung.notion.logProblem, contains('Insert content'));
        expect(samsung.notion.logUnsent, 1);
        expect(
          samsung.notion.problem,
          isNull,
          reason: 'the Schedule still syncs',
        );

        log.canInsert = true;
        await samsung.notion.sync();
        expect(samsung.notion.logProblem, isNull);
        expect(samsung.notion.logUnsent, 0);
        expect(log.live, hasLength(1));
      },
    );

    test('a wrong column stops it before anything is written', () async {
      final samsung = await device('android');
      log.columns['Focus (min)'] = 'rich_text';
      studied(samsung);
      final check = await samsung.notion.check(FakeSchedule.token);
      expect(check.log?.ok, isFalse);
      await samsung.notion.connect(FakeSchedule.token, check);
      expect(samsung.notion.logLinked, isFalse);
      expect(samsung.notion.logProblem, contains('Focus (min)'));
      expect(creates(), 0);
    });

    test('turned off, nothing is sent or read', () async {
      final samsung = await device('android');
      await connect(samsung);
      samsung.notion.setLogSync(false);
      studied(samsung);
      await samsung.notion.sync();
      expect(log.live, isEmpty);
      expect(samsung.notion.logUnsent, 1);
      samsung.notion.setLogSync(true);
      await samsung.notion.sync();
      expect(log.live, hasLength(1));
    });

    test('a Focus Log made later is found', () async {
      final samsung = await device('android');
      final saved = Map.of(log.columns);
      log.columns.clear();
      // No such database yet: the connection sees only the Schedule.
      final check = await samsung.notion.check(FakeSchedule.token);
      expect(check.log?.ok, isNot(isTrue));
      await samsung.notion.connect(FakeSchedule.token, check);
      expect(samsung.notion.logLinked, isFalse);
      log.columns.addAll(saved);
      studied(samsung);
      clock.advance(const Duration(hours: 2));
      await samsung.notion.sync();
      expect(samsung.notion.logLinked, isTrue);
      expect(log.live, hasLength(1));
    });
  });
}
