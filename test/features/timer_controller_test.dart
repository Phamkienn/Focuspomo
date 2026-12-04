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

  test('the state on disk is the state in memory after each step', () async {
    final app = await open();
    app.timer.start();
    final saved = TimerState.fromJson(app.kv.getJson('timer.state'));
    expect(saved, app.timer.state);
  });
}
