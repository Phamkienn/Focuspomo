import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pomo/core/clock.dart';
import 'package:pomo/domain/focus_session.dart';
import 'package:pomo/domain/task.dart';
import 'package:pomo/domain/timer_engine.dart';

const study = PomoTask(id: 'study', name: 'Học tập', colorValue: 0xFF029E4D);
const reading = PomoTask(
  id: 'reading',
  name: 'Đọc',
  colorValue: 0xFF029E4D,
  focusMinutes: 15,
  cycles: 2,
);

/// Drives the engine like the app does, keeping the events it produced.
class Harness {
  Harness(this.task) : state = engine.select(const TimerState(), task);

  static const engine = TimerEngine();
  final clock = FakeClock(DateTime.utc(2026, 12, 4, 8));
  final events = <TimerEvent>[];
  PomoTask task;
  TimerState state;
  var _ids = 0;

  String _id() => 's${++_ids}';

  void _apply(TimerStep step) {
    state = step.state;
    events.addAll(step.events);
  }

  void start() =>
      _apply(engine.start(state, task, clock.now(), newSessionId: _id()));
  void tickAfter(Duration d) {
    clock.advance(d);
    _apply(engine.tick(state, clock.now()));
  }

  void stopFocus() => _apply(engine.stopFocus(state, clock.now()));
  void extend() => _apply(engine.extend(state, clock.now()));
  void startRest() => _apply(engine.startRest(state, task, clock.now()));
  void skipRest() =>
      _apply(engine.skipRest(state, task, clock.now(), newSessionId: _id()));
  void stopRest() => _apply(engine.stopRest(state));

  /// Lets the running segment run to its end.
  void runToEnd() => tickAfter(state.remaining(clock.now()));

  List<FocusRecorded> get recorded =>
      events.whereType<FocusRecorded>().toList();
}

void main() {
  test('Start runs the first focus cycle with the task length', () {
    final h = Harness(study)..start();
    expect(h.state.phase, TimerPhase.focus);
    expect(h.state.cycle, 1);
    expect(h.state.totalCycles, 4);
    expect(h.state.remaining(h.clock.now()), const Duration(minutes: 25));

    h.tickAfter(const Duration(minutes: 10));
    expect(h.state.phase, TimerPhase.focus);
    expect(h.state.remaining(h.clock.now()), const Duration(minutes: 15));
    expect(h.events, isEmpty);
  });

  test('a finished cycle is recorded as completed', () {
    final h = Harness(study)..start();
    h.tickAfter(const Duration(minutes: 25));
    expect(h.state.phase, TimerPhase.focusDone);
    final r = h.recorded.single;
    expect(r.result, SessionResult.completed);
    expect(r.focusedSeconds, 25 * 60);
    expect(r.plannedSeconds, 25 * 60);
    expect(r.end.difference(r.start), const Duration(minutes: 25));
    expect((r.cycle, r.totalCycles), (1, 4));
    expect(h.events.last, isA<SegmentEnded>());
  });

  test('a cycle that ended while the app was closed keeps its real end', () {
    final h = Harness(study)..start();
    final start = h.clock.now();
    h.tickAfter(const Duration(hours: 3));
    expect(h.state.phase, TimerPhase.focusDone);
    expect(h.recorded.single.end, start.add(const Duration(minutes: 25)));
  });

  test('4 cycles: short breaks between, a long break at the end', () {
    final h = Harness(study)..start();
    final breaks = <RestKind?>[];
    for (var cycle = 1; cycle <= 4; cycle++) {
      expect(h.state.phase, TimerPhase.focus);
      expect(h.state.cycle, cycle);
      h.runToEnd();
      h.startRest();
      breaks.add(h.state.restKind);
      expect(h.state.phase, TimerPhase.rest);
      h.runToEnd();
      expect(h.state.phase, TimerPhase.idle);
      expect(h.state.restJustEnded, isTrue);
      if (cycle < 4) {
        expect(h.state.cycle, cycle + 1);
        h.start();
      }
    }
    expect(breaks, [
      RestKind.short,
      RestKind.short,
      RestKind.short,
      RestKind.long,
    ]);
    expect(h.state.cycle, 1, reason: 'the chain starts over');
    expect(h.recorded.map((r) => r.cycle), [1, 2, 3, 4]);
  });

  test('break lengths come from the task', () {
    final h = Harness(study.copyWith(cycles: 8))..start();
    final lengths = <Duration>[];
    for (var cycle = 1; cycle <= 8; cycle++) {
      h.runToEnd();
      h.startRest();
      lengths.add(h.state.segmentLength);
      h.runToEnd();
      if (cycle < 8) h.start();
    }
    const short = Duration(minutes: 5), long = Duration(minutes: 15);
    expect(lengths, [short, short, short, long, short, short, short, long]);
  });

  test(
    '2 cycles (fewer than the long-break interval): no long break at the end',
    () {
      final h = Harness(reading)..start();
      h.runToEnd();
      h.startRest();
      expect(h.state.restKind, RestKind.short);
      h.runToEnd();
      h.start();
      expect(h.state.cycle, 2);
      h.runToEnd();
      h.startRest();
      expect(h.state.phase, TimerPhase.idle);
      expect(h.state.cycle, 1);
      expect(h.state.restJustEnded, isFalse);
    },
  );

  test('exam mode: one cycle and no break', () {
    final h = Harness(study.copyWith(examMode: true, focusMinutes: 120))
      ..start();
    expect(h.state.totalCycles, 1);
    expect(h.state.remaining(h.clock.now()), const Duration(minutes: 120));
    h.runToEnd();
    expect(Harness.engine.restAfter(h.state, h.task), isNull);
    h.startRest();
    expect(h.state.phase, TimerPhase.idle);
  });

  test('short break 0 means the next cycle is ready at once', () {
    final h = Harness(study.copyWith(shortBreakMinutes: 0))..start();
    h.runToEnd();
    h.startRest();
    expect(h.state.phase, TimerPhase.idle);
    expect(h.state.cycle, 2);
  });

  test('long break 0 falls back to a short break mid-chain', () {
    final h = Harness(study.copyWith(cycles: 8, longBreakMinutes: 0));
    final s = h.state.copyWith(phase: TimerPhase.focusDone, cycle: 4);
    expect(Harness.engine.restAfter(s, h.task), RestKind.short);
    final last = s.copyWith(cycle: 8);
    expect(Harness.engine.restAfter(last, h.task), isNull);
  });

  group('hold to stop', () {
    test('under a minute: nothing is saved', () {
      final h = Harness(study)..start();
      h.tickAfter(const Duration(seconds: 59));
      h.stopFocus();
      expect(h.state.phase, TimerPhase.idle);
      expect(h.events.single, isA<FocusDiscarded>());
    });

    test('after a minute: saved as stopped, same cycle stays next', () {
      final h = Harness(study)..start();
      h.runToEnd();
      h.skipRest();
      h.tickAfter(const Duration(minutes: 7, seconds: 30));
      h.stopFocus();
      expect(h.state.phase, TimerPhase.idle);
      expect(h.state.cycle, 2);
      final r = h.recorded.last;
      expect(r.result, SessionResult.stopped);
      expect(r.focusedSeconds, 7 * 60 + 30);
      expect(r.plannedSeconds, 25 * 60);
      expect(r.cycle, 2);
    });
  });

  group('+5 min', () {
    test('adds time to the same session', () {
      final h = Harness(study)..start();
      h.runToEnd();
      final id = h.recorded.single.sessionId;
      h.extend();
      expect(h.state.phase, TimerPhase.focus);
      expect(h.state.extending, isTrue);
      expect(h.state.remaining(h.clock.now()), const Duration(minutes: 5));
      h.runToEnd();
      expect(h.state.phase, TimerPhase.focusDone);
      final ext = h.events.whereType<FocusExtended>().single;
      expect(ext.sessionId, id);
      expect(ext.addedSeconds, 300);
      expect(h.recorded, hasLength(1), reason: 'no second session');
    });

    test('stopping an extension keeps the minutes done so far', () {
      final h = Harness(study)..start();
      h.runToEnd();
      h.extend();
      h.tickAfter(const Duration(minutes: 2));
      h.stopFocus();
      expect(h.state.phase, TimerPhase.focusDone);
      expect(h.events.whereType<FocusExtended>().single.addedSeconds, 120);
    });
  });

  test('skip break starts the next cycle now', () {
    final h = Harness(study)..start();
    h.runToEnd();
    h.skipRest();
    expect(h.state.phase, TimerPhase.focus);
    expect(h.state.cycle, 2);
    expect(h.state.sessionId, isNot(h.recorded.single.sessionId));
  });

  test('skip break after the last cycle ends the chain', () {
    final h = Harness(reading)..start();
    h.runToEnd();
    h.skipRest();
    h.runToEnd();
    h.skipRest();
    expect(h.state.phase, TimerPhase.idle);
    expect(h.state.cycle, 1);
  });

  test('stop break: next cycle ready, no "break over" banner', () {
    final h = Harness(study)..start();
    h.runToEnd();
    h.startRest();
    h.tickAfter(const Duration(minutes: 2));
    h.stopRest();
    expect(h.state.phase, TimerPhase.idle);
    expect(h.state.cycle, 2);
    expect(h.state.restJustEnded, isFalse);
  });

  test('actions that do not fit the phase change nothing', () {
    final h = Harness(study);
    final idle = h.state;
    expect(Harness.engine.stopFocus(idle, h.clock.now()).state, idle);
    expect(Harness.engine.extend(idle, h.clock.now()).state, idle);
    expect(Harness.engine.stopRest(idle).state, idle);
    h.start();
    final running = h.state;
    expect(Harness.engine.select(running, reading), running);
    expect(Harness.engine.finish(running).state, running);
  });

  test('choosing another task starts it from cycle 1', () {
    final h = Harness(study)..start();
    h.runToEnd();
    h.startRest();
    h.stopRest();
    expect(h.state.cycle, 2);
    expect(Harness.engine.select(h.state, study).cycle, 2);
    final other = Harness.engine.select(h.state, reading);
    expect((other.taskId, other.cycle, other.totalCycles), ('reading', 1, 2));
  });

  test('remaining time never grows when the clock goes back', () {
    final h = Harness(study)..start();
    h.clock.advance(const Duration(minutes: -30));
    expect(h.state.remaining(h.clock.now()), const Duration(minutes: 25));
  });

  group('saved state', () {
    test('survives a round trip through JSON', () {
      final h = Harness(study)..start();
      h.runToEnd();
      h.startRest();
      final json = jsonDecode(jsonEncode(h.state.toJson()));
      expect(TimerState.fromJson(json as Map<String, Object?>), h.state);
    });

    test('unknown or broken data gives an idle timer', () {
      expect(TimerState.fromJson(null), const TimerState());
      expect(TimerState.fromJson({'v': 99}), const TimerState());
      expect(
        TimerState.fromJson({'v': 1, 'phase': 'flying'}),
        const TimerState(),
      );
    });
  });
}
