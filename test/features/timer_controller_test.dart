import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:pomo/app_services.dart';
import 'package:pomo/core/clock.dart';
import 'package:pomo/domain/focus_session.dart';
import 'package:pomo/domain/timer_engine.dart';

import '../support/test_app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late TestDevice device;
  late FakeClock clock;

  setUp(() {
    device = TestDevice();
    clock = FakeClock(DateTime.utc(2026, 12, 4, 8));
  });

  Future<AppServices> open() async {
    final services = await device.open(clock: clock);
    addTearDown(services.dispose);
    return services;
  }

  List<FocusSession> allSessions(AppServices app) =>
      app.sessions.between(DateTime.utc(2026), DateTime.utc(2027));

  test(
    'a cycle that ended while the app was closed is saved on start',
    () async {
      final first = await open();
      first.timer.start();
      final started = clock.now();
      first.dispose();

      clock.advance(const Duration(hours: 2));
      final app = await open();
      expect(app.timer.state.phase, TimerPhase.focusDone);
      final session = allSessions(app).single;
      expect(session.end, started.add(const Duration(minutes: 25)));
      expect(session.result, SessionResult.completed);
      expect(device.alerts.rings, 0, reason: 'the notification already rang');
    },
  );

  test('a break that ended while closed leaves the next cycle ready', () async {
    final first = await open();
    first.timer
      ..start()
      ..startRest(); // not finished yet: nothing happens
    clock.advance(const Duration(minutes: 25));
    first.timer.didChangeAppLifecycleState(AppLifecycleState.resumed);
    first.timer.startRest();
    expect(first.timer.state.phase, TimerPhase.rest);
    first.dispose();

    clock.advance(const Duration(minutes: 30));
    final app = await open();
    expect(app.timer.state.phase, TimerPhase.idle);
    expect(app.timer.state.cycle, 2);
    expect(app.timer.state.restJustEnded, isTrue);
  });

  test('editing the shown task while idle updates its cycles', () async {
    final app = await open();
    final task = app.timer.task;
    expect(app.timer.state.totalCycles, 4);
    app.tasks.save(task.copyWith(cycles: 6));
    expect(app.timer.state.totalCycles, 6);
    app.tasks.save(task.copyWith(examMode: true));
    expect(app.timer.state.totalCycles, 1);
  });

  test('deleting the shown task falls back to the first one', () async {
    final app = await open();
    final reading = app.tasks.tasks.last;
    app.timer.selectTask(reading);
    expect(app.timer.task.name, 'Đọc');
    expect(app.tasks.archive(reading.id), isTrue);
    expect(app.timer.task.name, 'Học tập');
    expect(
      app.tasks.archive(app.timer.task.id),
      isFalse,
      reason: 'the last task stays',
    );
  });

  test('sessions keep the task name even after the task is deleted', () async {
    final app = await open();
    final reading = app.tasks.tasks.last;
    app.timer
      ..selectTask(reading)
      ..start();
    clock.advance(const Duration(minutes: 15));
    app.timer.didChangeAppLifecycleState(AppLifecycleState.resumed);
    app.tasks.archive(reading.id);

    final session = allSessions(app).single;
    expect(session.taskName, 'Đọc');
    expect(session.device, 'test');
  });

  test(
    'notifications never name the task (they show on the lock screen)',
    () async {
      final app = await open();
      final name = app.timer.task.name;
      final seen = <String?>[];
      void look() {
        final a = device.alerts;
        seen.addAll([
          a.runningTitle,
          a.runningText,
          a.doneTitle,
          a.doneBody,
          a.pause?.title,
          a.pause?.body,
          a.pause?.runningTitle,
          a.pause?.runningText,
        ]);
      }

      app.timer.start();
      look();
      app.timer.pause();
      look();
      app.timer.resume();
      clock.advance(const Duration(minutes: 26));
      app.timer.didChangeAppLifecycleState(AppLifecycleState.resumed);
      app.timer.startRest();
      look();
      app.settings.update((s) => s.copyWith(autoContinue: true));
      look();
      expect(seen.whereType<String>(), isNotEmpty);
      for (final text in seen.whereType<String>()) {
        expect(text, isNot(contains(name)));
      }
    },
  );

  group('pause', () {
    test('the end alarm waits for the pause; resume moves it', () async {
      final app = await open();
      final alerts = device.alerts;
      app.timer.start();
      expect(app.timer.canPause, isTrue);
      expect(app.timer.pausesLeft, 2);
      clock.advance(const Duration(minutes: 10));
      app.timer.pause();

      final now = clock.now();
      expect(app.timer.state.isPaused, isTrue);
      expect(app.timer.canPause, isFalse);
      expect(app.timer.pausesLeft, 1);
      expect(app.timer.pauseLeft, const Duration(minutes: 5));
      expect(app.timer.remaining, const Duration(minutes: 15));
      expect(alerts.pause!.until, now.add(const Duration(minutes: 5)));
      // If nobody comes back, the focus runs on after the pause.
      expect(alerts.end, now.add(const Duration(minutes: 20)));
      expect(alerts.runningTitle, 'Tạm dừng');
      expect(alerts.pause!.runningTitle, 'Đang tập trung');

      clock.advance(const Duration(minutes: 2));
      app.timer.resume();
      expect(app.timer.state.isPaused, isFalse);
      expect(alerts.pause, isNull);
      expect(alerts.end, clock.now().add(const Duration(minutes: 15)));
      expect(alerts.runningTitle, 'Đang tập trung');

      clock.advance(const Duration(minutes: 15));
      app.timer.didChangeAppLifecycleState(AppLifecycleState.resumed);
      final session = allSessions(app).single;
      expect(session.result, SessionResult.completed);
      expect(session.focusedSeconds, 25 * 60);
      expect((session.pauses, session.pausedSeconds), (1, 120));
    });

    test('a pause that ran out while closed: the focus ran on', () async {
      final first = await open();
      first.timer.start();
      clock.advance(const Duration(minutes: 5));
      first.timer.pause();
      first.dispose();

      clock.advance(const Duration(minutes: 8));
      final app = await open();
      expect(app.timer.state.phase, TimerPhase.focus);
      expect(app.timer.state.isPaused, isFalse);
      expect(app.timer.remaining, const Duration(minutes: 17));
      expect(device.alerts.rings, 0, reason: 'the notification already rang');
      expect(device.alerts.pause, isNull);
    });

    test('hold to stop while paused saves the focus done', () async {
      final app = await open();
      app.timer.start();
      clock.advance(const Duration(minutes: 6));
      app.timer.pause();
      clock.advance(const Duration(minutes: 1));
      app.timer.stopFocus();
      final session = allSessions(app).single;
      expect(session.result, SessionResult.stopped);
      expect(session.focusedSeconds, 6 * 60);
      expect((session.pauses, session.pausedSeconds), (1, 60));
      expect(device.alerts.end, isNull);
    });

    test('settings: fewer pauses, or none in exam mode', () async {
      final app = await open();
      app.settings.update((s) => s.copyWith(maxPauses: 1, pauseMinutes: 10));
      app.timer.start();
      app.timer.pause();
      expect(app.timer.pauseLeft, const Duration(minutes: 10));
      app.timer.resume();
      expect(app.timer.canPause, isFalse);
      expect(app.timer.pausesLeft, 0);

      app.settings.update((s) => s.copyWith(maxPauses: 0));
      app.timer.stopFocus();
      app.timer.start();
      expect(app.timer.canPause, isFalse);

      app.settings.update((s) => s.copyWith(maxPauses: 2));
      app.timer.stopFocus();
      app.tasks.save(app.timer.task.copyWith(examMode: true));
      app.timer.start();
      expect(app.timer.canPause, isFalse);
    });
  });

  group('auto-continue', () {
    test('break and next cycle start by themselves', () async {
      final app = await open();
      final alerts = device.alerts;
      app.settings.update((s) => s.copyWith(autoContinue: true));
      app.timer.start();
      expect(alerts.doneBody, 'Xong cycle 1/4. Đang nghỉ ngắn.');

      clock.advance(const Duration(minutes: 25));
      app.timer.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(app.timer.state.phase, TimerPhase.rest);
      expect(alerts.doneBody, 'Cycle 2/4 đã bắt đầu.');

      clock.advance(const Duration(minutes: 5));
      app.timer.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(app.timer.state.phase, TimerPhase.focus);
      expect(app.timer.state.cycle, 2);
      expect(allSessions(app), hasLength(1));
    });

    test('turning it on mid-focus updates the alert at once', () async {
      final app = await open();
      app.timer.start();
      expect(device.alerts.doneBody, 'Xong cycle 1/4. Nghỉ ngắn nhé.');
      app.settings.update((s) => s.copyWith(autoContinue: true));
      expect(device.alerts.doneBody, 'Xong cycle 1/4. Đang nghỉ ngắn.');
    });

    test('a closed app catches up over several cycles', () async {
      final first = await open();
      first.settings.update((s) => s.copyWith(autoContinue: true));
      first.timer.start();
      first.dispose();

      clock.advance(const Duration(minutes: 65));
      final app = await open();
      expect(app.timer.state.phase, TimerPhase.focus);
      expect(app.timer.state.cycle, 3);
      expect(app.timer.remaining, const Duration(minutes: 20));
      expect(allSessions(app), hasLength(2));
    });
  });

  test('the state on disk is the state in memory after each step', () async {
    final app = await open();
    app.timer.start();
    final saved = TimerState.fromJson(app.kv.getJson('timer.state'));
    expect(saved, app.timer.state);
  });
}
