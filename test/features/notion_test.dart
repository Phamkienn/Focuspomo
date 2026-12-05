import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:pomo/app_services.dart';
import 'package:pomo/core/clock.dart';
import 'package:pomo/domain/cycle_planner.dart';
import 'package:pomo/domain/focus_session.dart';
import 'package:pomo/domain/schedule.dart';
import 'package:pomo/domain/timer_engine.dart';
import 'package:pomo/features/notion/day_plan.dart';
import 'package:pomo/features/notion/notion_controller.dart';
import 'package:pomo/services/notion/notion_errors.dart';
import 'package:pomo/services/notion/notion_http.dart';

import '../support/fake_schedule.dart';
import '../support/test_app.dart';

// Everything here is a made-up schedule; no real Notion content.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late TestDevice device;
  late FakeClock clock;
  late FakeSchedule schedule;
  final today = DateTime(2026, 12, 7);

  setUp(() {
    device = TestDevice();
    clock = FakeClock(DateTime(2026, 12, 7, 8));
    schedule = FakeSchedule(device.notion);
    schedule
      ..add(
        'W1 · Practice',
        today,
        types: ['🔤 Vocabulary', '🎧 Listening'],
        todos: [
          'Block 1 · Vocabulary (15–20 min): 20 new cards',
          'Block 2 · Listening (10 min): short talks',
        ],
      )
      ..add(
        'W1 · Next day',
        DateTime(2026, 12, 8),
        types: ['🎧 Listening'],
        todos: ['Block 1 · Listening (30 min)'],
      )
      ..add(
        'Finish the deck',
        DateTime(2026, 12, 7),
        end: DateTime(2026, 12, 27),
        status: 'In progress',
      )
      ..add('Long ago', DateTime(2026, 10, 1), todos: ['Old (10 min)']);
  });

  Future<AppServices> open() async {
    final services = await device.open(clock: clock);
    addTearDown(services.dispose);
    return services;
  }

  Future<AppServices> connected() async {
    final app = await open();
    final check = await app.notion.check(FakeSchedule.token);
    expect(check.canConnect, isTrue);
    await app.notion.connect(FakeSchedule.token, check);
    return app;
  }

  /// Lets queued work (the write-back started by a finished block) run.
  Future<void> settle(AppServices app) async {
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
      await app.notion.sync();
    }
  }

  group('connecting', () {
    test('tokens are opaque; only sure mistakes are caught', () {
      String? clean(String raw) => NotionController.cleanToken(raw);
      final token = FakeSchedule.token;
      expect(clean(token), token);
      expect(clean(' $token\n'), token);
      expect(clean('Bearer $token'), token);
      expect(clean('secret_${'x' * 43}'), isNotNull);
      // Notion's newer API tokens have no fixed prefix or alphabet.
      for (final shape in [
        'eyJ${'a' * 30}.eyJ${'b' * 60}.${'c-_' * 20}',
        '${'Ab9+/' * 10}==',
        'ntn_${'a' * 200}',
      ]) {
        expect(clean(shape), shape);
      }
      for (final bad in [
        '',
        'ntn_short',
        'ntn_${'a' * 20} ${'b' * 20}',
        'ntn_${'a' * 20}\n${'b' * 20}',
        'app.notion.com/developers/connections',
        'https://app.notion.com/developers/connections/${'a' * 32}',
        'ghp_${'a' * 36}',
        'sk-${'a' * 40}',
        'x' * 3000,
      ]) {
        expect(clean(bad), isNull, reason: bad);
      }
    });

    test(
      'a clean integration connects, the token stays out of the database',
      () async {
        final app = await open();
        final check = await app.notion.check(FakeSchedule.token);
        expect(check.chosen?.name, 'Schedule');
        expect(check.access?.clean, isTrue);
        expect(check.access?.schedulePages, 4);
        expect(
          device.notionTokens.token,
          isNull,
          reason: 'check saves nothing',
        );

        await app.notion.connect(FakeSchedule.token, check);
        expect(app.notion.connected, isTrue);
        expect(device.notionTokens.token, FakeSchedule.token);
        final rows = app.db.raw.select('SELECT key, value FROM kv');
        for (final row in rows) {
          expect(
            row['value'] as String,
            isNot(contains('ntn_')),
            reason: '${row['key']}',
          );
        }
        expect(app.notion.link?.warning, isNull);
        expect(schedule.onlyNeededColumns, isTrue);
        expect(device.notion.sent.every(FakeSchedule.allowed), isTrue);
        expect(device.notion.writes(), isEmpty);
      },
    );

    test('seeing more than the Schedule gives a warning', () async {
      schedule.otherPages.addAll(['Private notes', 'Research']);
      final app = await open();
      final check = await app.notion.check(FakeSchedule.token);
      expect(check.access?.clean, isFalse);
      expect(check.access?.otherPages, 2);
      expect(check.access?.otherPageTitles, ['Private notes', 'Research']);
      await app.notion.connect(FakeSchedule.token, check);
      expect(app.notion.link?.warning, contains('2 trang ngoài Schedule'));
    });

    test('a wrong column stops the connection with the reason', () async {
      schedule.dateType = 'rich_text';
      final app = await open();
      final check = await app.notion.check(FakeSchedule.token);
      expect(check.canConnect, isFalse);
      expect(
        check.schema?.problems.single,
        'Cột “Due date” phải là kiểu Date, đang là kiểu Text.',
      );
      await app.notion.connect(FakeSchedule.token, check);
      expect(app.notion.connected, isFalse);
      expect(device.notionTokens.token, isNull);
    });

    test('a wrong token says so', () async {
      device.notion.fallback = (_) => const NotionResponse(401, null);
      final app = await open();
      final check = await app.notion.check('ntn_${'z' * 46}');
      expect(check.error?.kind, NotionErrorKind.unauthorized);
      expect(check.canConnect, isFalse);
    });

    test('disconnecting forgets the token and the copy', () async {
      final app = await connected();
      await app.notion.disconnect();
      expect(device.notionTokens.token, isNull);
      expect(app.notion.entries, isEmpty);
      expect(app.kv.get(NotionController.cacheKey), isNull);
      expect(app.kv.get(NotionController.linkKey), isNull);
    });
  });

  group('reading the Schedule', () {
    test('today, goals, and the to-dos of today', () async {
      final app = await connected();
      final plan = app.notion.today();
      expect(plan.today.single.title, 'W1 · Practice');
      expect(plan.today.single.blocks.map((b) => b.name), [
        'Vocabulary',
        'Listening',
      ]);
      expect(plan.goals.single.title, 'Finish the deck');
      expect(plan.overdue, isEmpty, reason: 'too old to show');
      expect(plan.upcoming, isEmpty, reason: 'today has a session');
      expect(app.notion.problem, isNull);
    });

    test('Task types become tags with Notion colors', () async {
      final app = await connected();
      final names = app.tasks.tasks.map((t) => t.name);
      expect(names, containsAll(['Vocabulary', 'Listening']));
      final vocab = app.tasks.tasks.firstWhere((t) => t.name == 'Vocabulary');
      expect(vocab.colorValue, NotionController.colorFor('purple', const []));
      final entry = app.notion.today().today.single;
      expect(app.notion.tagFor(entry, entry.blocks.first)?.id, vocab.id);
    });

    test('with nothing today, the next day is shown', () async {
      clock.set(DateTime(2026, 12, 5, 9));
      final app = await connected();
      final plan = app.notion.today();
      expect(plan.today, isEmpty);
      expect(plan.upcoming.map((e) => e.title), ['W1 · Practice']);
      expect(plan.upcoming.single.blocks, hasLength(2));
    });

    test('unchanged pages are not read again', () async {
      final app = await connected();
      final before = device.notion.sent
          .where((r) => r.path.endsWith('/children'))
          .length;
      await app.notion.sync();
      final after = device.notion.sent
          .where((r) => r.path.endsWith('/children'))
          .length;
      expect(after, before);
    });

    test('offline keeps the last copy', () async {
      final app = await connected();
      device.notion.failure = const NotionException(NotionErrorKind.offline);
      await app.notion.sync();
      expect(app.notion.problem, contains('Không có mạng'));
      expect(app.notion.today().today, hasLength(1));
      expect(app.notion.log.first.ok, isFalse);
    });

    test('a column changed after connecting: stop, write nothing', () async {
      final app = await connected();
      schedule.dateType = 'select';
      await app.notion.sync();
      expect(app.notion.problem, contains('Due date'));
      expect(device.notion.writes(), isEmpty);
    });
  });

  group('running a session', () {
    test('splits follow the block and the tag', () async {
      final app = await connected();
      final entry = app.notion.today().today.single;
      final vocab = app.notion.tagFor(entry, entry.blocks.first)!;
      final splits = app.notion.splitsFor(entry.blocks.first, vocab);
      expect(splits.first.recommended, isTrue);
      expect(splits.first.focusTotal, inInclusiveRange(15, 20));
      final noTime = app.notion.splitsFor(
        const ScheduleBlock(id: null, text: 'Vocabulary: review'),
        vocab,
      );
      expect(noTime.single.focusMinutes, vocab.focusMinutes);
    });

    test('the whole session runs, ticks Notion and ends Done', () async {
      final app = await connected();
      app.settings.update((s) => s.copyWith(autoContinue: true));
      final entry = app.notion.today().today.single;
      final run = app.notion.plan(
        entry,
        entry.openBlocks,
        choices: {
          entry.blocks.first.key(entry.pageId): const SplitOption(
            cycles: 1,
            focusMinutes: 20,
            breakMinutes: 5,
          ),
        },
      )!;
      expect(run.totalCycles, 2);
      expect(app.timer.startRun(run), isTrue);
      expect(app.timer.state.phase, TimerPhase.focus);
      expect(app.timer.state.totalCycles, 2);
      expect(app.timer.task.name, 'Vocabulary');
      expect(app.timer.remaining, const Duration(minutes: 20));
      // The lock screen never shows the plan, the block or the tag.
      final alerts = device.alerts;
      final shown = [alerts.runningTitle, alerts.runningText, alerts.doneTitle];
      expect(shown.whereType<String>(), hasLength(3));
      for (final text in shown.whereType<String>()) {
        for (final word in ['W1', 'Practice', 'Vocabulary', 'Block']) {
          expect(text, isNot(contains(word)));
        }
      }
      await settle(app);
      expect(schedule.page('W1 · Practice').status, 'In progress');

      // Block 1 ends → break → Block 2 (10 min) starts by itself.
      clock.advance(const Duration(minutes: 20));
      app.timer.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(app.timer.state.phase, TimerPhase.rest);
      await settle(app);
      expect(
        schedule.todo('Block 1 · Vocabulary (15–20 min): 20 new cards').checked,
        isTrue,
      );
      expect(schedule.page('W1 · Practice').status, 'In progress');

      clock.advance(const Duration(minutes: 5));
      app.timer.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(app.timer.state.phase, TimerPhase.focus);
      expect(app.timer.state.cycle, 2);
      expect(app.timer.task.name, 'Listening');
      expect(app.timer.remaining, const Duration(minutes: 10));

      clock.advance(const Duration(minutes: 10));
      app.timer.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(app.timer.state.phase, TimerPhase.focusDone);
      await settle(app);
      expect(
        schedule.todo('Block 2 · Listening (10 min): short talks').checked,
        isTrue,
      );
      expect(schedule.page('W1 · Practice').status, 'Done');
      expect(app.notion.pending, 0);

      app.timer.finish();
      expect(app.timer.run, isNull);
      expect(app.timer.state.phase, TimerPhase.idle);

      final sessions = app.sessions.between(
        DateTime.utc(2026),
        DateTime.utc(2027),
      );
      expect(sessions.map((s) => (s.taskName, s.focusedSeconds ~/ 60)), [
        ('Vocabulary', 20),
        ('Listening', 10),
      ]);
      expect(
        sessions.every((s) => s.result == SessionResult.completed),
        isTrue,
      );
      // Never more than: one status per step, one tick per block.
      expect(device.notion.writes(), hasLength(4));
    });

    test('offline: writes wait, then go in order', () async {
      final app = await connected();
      final entry = app.notion.today().today.single;
      device.notion.failure = const NotionException(NotionErrorKind.offline);
      app.timer.startRun(app.notion.plan(entry, [entry.blocks.last])!);
      clock.advance(const Duration(minutes: 10));
      app.timer.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await settle(app);
      expect(app.notion.pending, 2, reason: 'start + tick wait');

      device.notion.failure = null;
      await app.notion.sync();
      expect(app.notion.pending, 0);
      expect(
        schedule.todo('Block 2 · Listening (10 min): short talks').checked,
        isTrue,
      );
      expect(
        schedule.page('W1 · Practice').status,
        'In progress',
        reason: 'Block 1 is not done',
      );
    });

    test('write-back off: Notion is only read', () async {
      final app = await connected();
      app.notion.setWriteBack(false);
      final entry = app.notion.today().today.single;
      app.timer.startRun(app.notion.plan(entry, entry.openBlocks)!);
      clock.advance(const Duration(hours: 2));
      app.timer.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await settle(app);
      expect(device.notion.writes(), isEmpty);
      expect(
        app.notion.isDone(entry, entry.blocks.first),
        isTrue,
        reason: 'still marked here',
      );
    });

    test('a session survives closing the app', () async {
      final first = await connected();
      final entry = first.notion.today().today.single;
      first.timer.startRun(first.notion.plan(entry, entry.openBlocks)!);
      final run = first.timer.run;
      first.dispose();

      final app = await open();
      expect(app.timer.run, run);
      expect(app.timer.task.name, 'Vocabulary');
    });

    test('blocks without a matching type ask, then remember', () async {
      schedule.add(
        'Odd day',
        today,
        types: ['🔤 Vocabulary', '🎧 Listening'],
        todos: ['Grammar drill (25 min)'],
      );
      final app = await connected();
      final entry = app.notion.today().today.firstWhere(
        (e) => e.title == 'Odd day',
      );
      expect(app.notion.tagFor(entry, entry.blocks.single), isNull);
      expect(app.notion.plan(entry, entry.blocks), isNull);
      final study = app.tasks.tasks.first;
      app.notion.rememberTag('Grammar drill', study);
      expect(app.notion.tagFor(entry, entry.blocks.single)?.id, study.id);
    });

    test('a mock test cannot be paused, and is one cycle', () async {
      schedule.add(
        'Test day',
        today,
        types: ['📝 Mock Test'],
        todos: ['Block 1 · Full Mock Test: 100 Qs in 90 min'],
      );
      final app = await connected();
      final entry = app.notion.today().today.firstWhere(
        (e) => e.title == 'Test day',
      );
      final tag = app.notion.tagFor(entry, entry.blocks.single)!;
      expect(tag.examMode, isTrue);
      final run = app.notion.plan(entry, entry.blocks)!;
      expect(run.blocks.single.cycles, 1);
      expect(run.blocks.single.focusMinutes, 90);
      app.timer.startRun(run);
      expect(app.timer.canPause, isFalse);
      app.timer.pause();
      expect(app.timer.state.isPaused, isFalse);
    });

    test('hold to stop keeps the session; picking a task leaves it', () async {
      final app = await connected();
      final entry = app.notion.today().today.single;
      app.timer.startRun(app.notion.plan(entry, entry.openBlocks)!);
      clock.advance(const Duration(minutes: 5));
      app.timer.stopFocus();
      expect(app.timer.run, isNotNull);
      expect(app.timer.state.cycle, 1);
      expect(app.timer.task.name, 'Vocabulary');

      app.timer.selectTask(app.tasks.tasks.first);
      expect(app.timer.run, isNull);
      expect(app.timer.state.cycle, 1);
      expect(app.kv.get('timer.run'), isNull);
    });

    test('skipping the break goes to the next block', () async {
      final app = await connected();
      final entry = app.notion.today().today.single;
      app.timer.startRun(app.notion.plan(entry, entry.openBlocks)!);
      clock.advance(const Duration(minutes: 20));
      app.timer.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(app.timer.state.phase, TimerPhase.focusDone);
      app.timer.skipRest();
      expect(app.timer.task.name, 'Listening');
      expect(app.timer.remaining, const Duration(minutes: 10));
    });

    test('the ruler changes the block, not the tag', () async {
      final app = await connected();
      final entry = app.notion.today().today.single;
      final run = app.notion.plan(entry, entry.openBlocks)!;
      app.timer.startRun(run);
      clock.advance(const Duration(minutes: 3));
      app.timer.stopFocus();
      final vocab = app.tasks.tasks.firstWhere((t) => t.name == 'Vocabulary');
      app.timer.setFocusMinutes(30);
      expect(app.timer.task.focusMinutes, 30);
      expect(app.tasks.byId(vocab.id)!.focusMinutes, vocab.focusMinutes);
    });
  });

  group('the calendar plan', () {
    test('two weeks back and a month ahead are kept', () async {
      schedule
        ..add(
          'Done last week',
          DateTime(2026, 12, 1),
          status: 'Done',
          todos: ['Block 1 · Reading (20 min)'],
        )
        ..add('Done long ago', DateTime(2026, 11, 1), status: 'Done')
        ..add(
          'In three weeks',
          DateTime(2026, 12, 28),
          todos: ['Block 1 · Listening (30 min)'],
        )
        ..add('In two months', DateTime(2027, 2, 7));
      final app = await connected();
      final titles = {for (final e in app.notion.entries) e.title};
      expect(
        titles,
        containsAll([
          'W1 · Practice',
          'W1 · Next day',
          'Done last week',
          'In three weeks',
          'Finish the deck',
        ]),
      );
      for (final gone in ['Done long ago', 'In two months', 'Long ago']) {
        expect(titles, isNot(contains(gone)));
      }
      // "Hôm nay" still only looks a week back.
      expect(app.notion.today().overdue, isEmpty);

      // Days close by have their to-dos; a Done row is done throughout.
      final lastWeek = app.notion.entriesOn(DateTime(2026, 12, 1)).single;
      expect(lastWeek.todosRead, isTrue);
      expect(app.notion.blocksOf(lastWeek).single.done, isTrue);

      // A day further away: read when the calendar shows it, once.
      final later = DateTime(2026, 12, 28);
      expect(app.notion.entriesOn(later).single.todosRead, isFalse);
      expect(
        app.notion
            .blocksOf(app.notion.entriesOn(later).single)
            .single
            .wholePage,
        isTrue,
      );
      final sent = device.notion.sent.length;
      await app.notion.readDays([later]);
      final read = app.notion.entriesOn(later).single;
      expect(read.todosRead, isTrue);
      expect(app.notion.blocksOf(read).single.name, 'Listening');
      expect(device.notion.sent.length, sent + 1);
      await app.notion.readDays([later]);
      expect(device.notion.sent.length, sent + 1);
      expect(schedule.onlyNeededColumns, isTrue);
      expect(device.notion.sent.every(FakeSchedule.allowed), isTrue);
    });

    test(
      'to-dos of a page made days ahead are read when its day comes',
      () async {
        schedule.add(
          'Far ahead',
          DateTime(2026, 12, 17),
          todos: [
            'Block 1 · Vocabulary (15 min)',
            'Block 2 · Listening (10 min)',
          ],
        );
        final app = await connected();
        expect(
          app.notion.entriesOn(DateTime(2026, 12, 17)).single.todosRead,
          isFalse,
        );
        // Ten days on, the page unchanged: its to-dos are read all the same.
        clock.advance(const Duration(days: 10));
        await app.notion.sync();
        final entry = app.notion.today().today.single;
        expect(entry.title, 'Far ahead');
        expect(
          [for (final b in entry.blocks) b.name],
          ['Vocabulary', 'Listening'],
        );
      },
    );

    test('blocks still to study are placed on the timeline', () async {
      schedule.add(
        'Evening mock',
        DateTime(2026, 12, 8),
        at: DateTime(2026, 12, 8, 19),
        types: ['📝 Mock Test'],
        todos: ['Full Mock Test (2h)'],
      );
      final app = await connected();
      final now = DateTime(2026, 12, 7, 8, 2);
      List<PlanSlot> slots(DateTime day) =>
          app.notion.slotsFor(day, now: now, today: today);

      // Today: one after another from the next five minutes.
      final entry = app.notion.today().today.single;
      final blocks = app.notion.blocksOf(entry);
      var plan = slots(today);
      expect([for (final p in plan) p.label], ['Vocabulary', 'Listening']);
      expect(plan.first.start, DateTime(2026, 12, 7, 8, 5));
      expect(plan.first.fixed, isFalse);
      expect(
        plan.first.end,
        plan.first.start.add(Duration(minutes: blocks.first.wallMinutes)),
      );
      expect(
        plan.last.start,
        plan.first.end.add(Duration(minutes: blocks.first.split!.breakMinutes)),
      );

      // A block done is no longer planned.
      app.notion.blockDone(app.notion.plan(entry, [entry.blocks.first])!, 0);
      plan = slots(today);
      expect([for (final p in plan) p.label], ['Listening']);
      expect(plan.single.start, DateTime(2026, 12, 7, 8, 5));

      // Tomorrow: only the session with a time, at that time.
      plan = slots(DateTime(2026, 12, 8));
      expect(plan.single.label, 'Full Mock Test');
      expect(plan.single.start, DateTime(2026, 12, 8, 19));
      expect(plan.single.fixed, isTrue);
      expect(plan.single.end.difference(plan.single.start).inMinutes, 120);

      // Days gone by: what was done is on the timeline already.
      expect(slots(DateTime(2026, 12, 6)), isEmpty);
    });
  });
}
