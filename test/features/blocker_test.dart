import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:pomo/app_services.dart';
import 'package:pomo/core/clock.dart';
import 'package:pomo/domain/block_list.dart';
import 'package:pomo/domain/task.dart';
import 'package:pomo/domain/timer_engine.dart';
import 'package:pomo/services/app_blocker.dart';

import '../support/test_app.dart';

const study = PomoTask(id: 'study', name: 'Học tập', colorValue: 0xFF029E4D);
const tiktok = BlockedApp(id: 'com.zhiliaoapp.musically', label: 'TikTok');
const youtube = BlockedApp(id: 'com.google.android.youtube', label: 'YouTube');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('block list', () {
    test('keeps apps sorted and words unique', () {
      final list = const BlockList()
          .withApp(youtube)
          .withApp(tiktok)
          .withApp(tiktok)
          .withKeyword(' YouTube ')
          .withKeyword('youtube')
          .withKeyword('  ');
      expect(list.apps.map((a) => a.label), ['TikTok', 'YouTube']);
      expect(list.keywords, ['YouTube']);
      expect(list.length, 3);
      expect(list.withoutApp(tiktok.id).ids, {youtube.id});
      expect(list.withoutKeyword('YouTube').keywords, isEmpty);
    });

    test('survives JSON; anything odd gives an empty list', () {
      final list = const BlockList().withApp(tiktok).withKeyword('Netflix');
      expect(BlockList.fromJson(list.toJson()), list);
      expect(BlockList.fromJson(null), const BlockList());
      expect(BlockList.fromJson({'v': 9}), const BlockList());
      expect(
        BlockList.fromJson({
          'v': 1,
          'apps': [
            {'id': 3},
            'x',
            {'id': 'a', 'label': 'A'},
          ],
          'keywords': [1, '', 'Reddit'],
        }),
        const BlockList(
          apps: [BlockedApp(id: 'a', label: 'A')],
          keywords: ['Reddit'],
        ),
      );
    });
  });

  group('what is blocked when', () {
    const engine = TimerEngine();
    final t0 = DateTime.utc(2026, 12, 6, 8);
    final list = const BlockList().withApp(tiktok);

    TimerState focus() => engine
        .start(
          engine.select(const TimerState(), study),
          study,
          t0,
          newSessionId: 's1',
        )
        .state;

    BlockSession? at(
      TimerState s, {
      PomoTask task = study,
      BlockList? blocks,
      bool breaks = false,
      DateTime? now,
    }) => blockSessionFor(
      state: s,
      task: task,
      list: blocks ?? list,
      blockInBreaks: breaks,
      now: now ?? t0,
    );

    test('a focus blocks its list until it ends', () {
      final s = at(focus())!;
      expect(s.until, t0.add(const Duration(minutes: 25)));
      expect(s.endsAt, s.until);
      expect(s.title, 'Học tập · cycle 1/4');
      expect(s.ids, {tiktok.id});
      expect(s.paused, isFalse);
    });

    test('a pause still blocks, until the focus would end', () {
      final now = t0.add(const Duration(minutes: 10));
      final paused = engine
          .pause(focus(), study, const TimerRules(), now)
          .state;
      final s = at(paused, now: now.add(const Duration(minutes: 2)))!;
      expect(s.paused, isTrue);
      expect(s.endsAt, isNull);
      // 5 min of pause, then the 15 min left.
      expect(s.until, now.add(const Duration(minutes: 20)));
    });

    test(
      'nothing for an idle timer, Good job, or a task that does not block',
      () {
        expect(at(engine.select(const TimerState(), study)), isNull);
        final done = engine
            .tick(focus(), t0.add(const Duration(minutes: 25)))
            .state;
        expect(done.phase, TimerPhase.focusDone);
        expect(at(done), isNull);
        expect(at(focus(), task: study.copyWith(blockApps: false)), isNull);
        expect(at(focus(), blocks: const BlockList()), isNull);
      },
    );

    test('breaks block only when chosen', () {
      final end = t0.add(const Duration(minutes: 25));
      final done = engine.tick(focus(), end).state;
      final rest = engine.startRest(done, study, end).state;
      expect(at(rest, now: end), isNull);
      final s = at(rest, now: end, breaks: true)!;
      expect(s.title, 'Nghỉ ngắn · Học tập');
      expect(s.until, end.add(const Duration(minutes: 5)));
    });

    test('one-cycle tasks have no cycle in the title', () {
      final exam = study.copyWith(examMode: true);
      final s = engine
          .start(
            engine.select(const TimerState(), exam),
            exam,
            t0,
            newSessionId: 's1',
          )
          .state;
      expect(at(s, task: exam)!.title, 'Học tập');
    });
  });

  group('controller', () {
    late TestDevice device;
    late FakeClock clock;

    setUp(() {
      device = TestDevice();
      clock = FakeClock(DateTime.utc(2026, 12, 6, 8));
    });

    Future<AppServices> open() async {
      final services = await device.open(clock: clock);
      addTearDown(services.dispose);
      return services;
    }

    test('the list is kept; a focus hands it to the platform', () async {
      final first = await open();
      expect(first.blocker.supported, isTrue);
      expect(first.blocker.setList(const BlockList().withApp(tiktok)), isTrue);
      first.dispose();

      final app = await open();
      expect(app.blocker.list.ids, {tiktok.id});
      expect(device.blocker.session, isNull);

      app.timer.start();
      final s = device.blocker.session!;
      expect(s.ids, {tiktok.id});
      expect(s.until, clock.now().add(const Duration(minutes: 25)));
      expect(app.blocker.session, s);

      // The countdown ticking does not resend anything.
      final sent = device.blocker.applied.length;
      clock.advance(const Duration(seconds: 3));
      app.timer.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(device.blocker.applied, hasLength(sent));

      clock.advance(const Duration(minutes: 1));
      app.timer.stopFocus();
      expect(device.blocker.session, isNull);
      expect(app.blocker.session, isNull);
    });

    test('a task that does not block leaves apps alone', () async {
      final app = await open();
      app.blocker.setList(const BlockList().withApp(tiktok));
      app.tasks.save(app.timer.task.copyWith(blockApps: false));
      app.timer.start();
      expect(device.blocker.session, isNull);
    });

    test('blocking survives closing the app', () async {
      final first = await open();
      first.blocker.setList(const BlockList().withApp(tiktok));
      first.timer.start();
      first.dispose();
      expect(device.blocker.session, isNotNull, reason: 'not cleared');

      clock.advance(const Duration(minutes: 3));
      await open();
      expect(device.blocker.session, isNotNull, reason: 'sent again');
    });

    test('strict mode: no list changes while blocking', () async {
      final app = await open();
      app.settings.update((s) => s.copyWith(strictBlock: true));
      app.blocker.setList(const BlockList().withApp(tiktok));
      expect(app.blocker.strictNow, isFalse);
      app.timer.start();
      expect(app.blocker.strictNow, isTrue);
      expect(app.blocker.setList(const BlockList()), isFalse);
      expect(app.blocker.list.ids, {tiktok.id});

      app.settings.update((s) => s.copyWith(strictBlock: false));
      expect(app.blocker.strictNow, isFalse);
      expect(app.blocker.setList(const BlockList()), isTrue);
      expect(device.blocker.session, isNull, reason: 'nothing left to block');
    });

    test('breaks are blocked when chosen', () async {
      final app = await open();
      app.blocker.setList(const BlockList().withApp(tiktok));
      app.timer.start();
      clock.advance(const Duration(minutes: 25));
      app.timer.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(device.blocker.session, isNull, reason: 'Good job');
      app.timer.startRest();
      expect(device.blocker.session, isNull);
      app.settings.update((s) => s.copyWith(blockInBreaks: true));
      expect(device.blocker.session?.title, 'Nghỉ ngắn · Học tập');
    });

    test('status is read again when the app comes back', () async {
      device.blocker.current = const BlockerStatus(restricted: true);
      final app = await open();
      await pumpEventQueue();
      expect(app.blocker.status.ready, isFalse);
      expect(app.blocker.status.restricted, isTrue);

      device.blocker.current = const BlockerStatus(
        allowed: true,
        running: true,
      );
      app.blocker.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await pumpEventQueue();
      expect(app.blocker.status.ready, isTrue);
    });

    test('a blocked window is reported (Windows)', () async {
      final app = await open();
      device.blocker.block('discord.exe');
      await pumpEventQueue();
      expect(app.blocker.lastBlocked.value, 'discord.exe');
    });
  });
}
