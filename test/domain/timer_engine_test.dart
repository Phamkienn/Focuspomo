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

  var rules = const TimerRules();
  bool get canPause => engine.canPause(state, task, rules);
  void pause() => _apply(engine.pause(state, task, rules, clock.now()));
  void resume() => _apply(engine.resume(state, clock.now()));

  /// Ticks with auto-continue on.
  void autoTickAfter(Duration d) {
    clock.advance(d);
    _apply(
      engine.tick(
        state,
        clock.now(),
        auto: AutoContinue(task: task, newSessionId: _id),
      ),
    );
  }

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

  group('pause', () {
    test('the countdown stands still while paused', () {
      final h = Harness(study)..start();
      h.tickAfter(const Duration(minutes: 10));
      h.pause();
      expect(h.state.isPaused, isTrue);
      expect(h.state.pauses, 1);
      h.tickAfter(const Duration(minutes: 3));
      expect(h.state.remaining(h.clock.now()), const Duration(minutes: 15));
      expect(h.state.pauseLeft(h.clock.now()), const Duration(minutes: 2));

      h.resume();
      expect(h.state.isPaused, isFalse);
      expect(h.state.pausedSeconds, 3 * 60);
      expect(h.state.remaining(h.clock.now()), const Duration(minutes: 15));
      h.runToEnd();
      final r = h.recorded.single;
      expect(r.result, SessionResult.completed);
      expect(r.focusedSeconds, 25 * 60);
      // The session spans the pause, but it does not count as focus.
      expect(r.end.difference(r.start), const Duration(minutes: 28));
      expect((r.pauses, r.pausedSeconds), (1, 3 * 60));
    });

    test('a pause that runs out resumes by itself, with an alert', () {
      final h = Harness(study)..start();
      h.tickAfter(const Duration(minutes: 5));
      h.pause();
      h.tickAfter(const Duration(minutes: 7));
      expect(h.state.isPaused, isFalse);
      expect(h.events.whereType<PauseEnded>(), hasLength(1));
      // 5 minutes of pause; the 2 minutes after it counted as focus.
      expect(h.state.pausedSeconds, 5 * 60);
      expect(h.state.remaining(h.clock.now()), const Duration(minutes: 18));
    });

    test('a long absence: the pause runs out, then the cycle ends', () {
      final h = Harness(study)..start();
      h.tickAfter(const Duration(minutes: 5));
      h.pause();
      h.tickAfter(const Duration(hours: 2));
      expect(h.state.phase, TimerPhase.focusDone);
      final r = h.recorded.single;
      // Ended where it would have: 25 min of focus plus the 5 min pause.
      expect(r.end.difference(r.start), const Duration(minutes: 30));
      expect((r.pauses, r.pausedSeconds), (1, 5 * 60));
    });

    test('at most maxPauses per cycle, and never in exam mode', () {
      final h = Harness(study)..start();
      for (var i = 0; i < 2; i++) {
        expect(h.canPause, isTrue);
        h.pause();
        expect(h.canPause, isFalse, reason: 'already paused');
        h.tickAfter(const Duration(minutes: 1));
        h.resume();
      }
      expect(h.canPause, isFalse);
      h.pause();
      expect(h.state.isPaused, isFalse);
      expect(h.state.pauses, 2);

      // The next cycle starts with a fresh allowance.
      h.runToEnd();
      h.skipRest();
      expect(h.state.pauses, 0);
      expect(h.canPause, isTrue);

      final exam = Harness(study.copyWith(examMode: true))..start();
      expect(exam.canPause, isFalse);
      exam.pause();
      expect(exam.state.isPaused, isFalse);
    });

    test('rules: 0 pauses or 0 minutes turn pausing off', () {
      final h = Harness(study)..start();
      h.rules = const TimerRules(maxPauses: 0);
      expect(h.canPause, isFalse);
      h.rules = const TimerRules(pauseMinutes: 0);
      expect(h.canPause, isFalse);
      h.rules = const TimerRules(maxPauses: 1, pauseMinutes: 10);
      h.pause();
      expect(h.state.pauseLeft(h.clock.now()), const Duration(minutes: 10));
    });

    test('no pausing during a break or before starting', () {
      final h = Harness(study);
      expect(h.canPause, isFalse);
      h.start();
      h.runToEnd();
      expect(h.canPause, isFalse);
      h.startRest();
      expect(h.canPause, isFalse);
    });

    test('hold to stop while paused: the pause is not focus time', () {
      final h = Harness(study)..start();
      h.tickAfter(const Duration(minutes: 4));
      h.pause();
      h.tickAfter(const Duration(minutes: 3));
      h.stopFocus();
      expect(h.state.phase, TimerPhase.idle);
      final r = h.recorded.single;
      expect(r.result, SessionResult.stopped);
      expect(r.focusedSeconds, 4 * 60);
      expect((r.pauses, r.pausedSeconds), (1, 3 * 60));
    });

    test('a pause under a minute of focus is still too short to save', () {
      final h = Harness(study)..start();
      h.tickAfter(const Duration(seconds: 20));
      h.pause();
      h.tickAfter(const Duration(minutes: 4));
      h.stopFocus();
      expect(h.recorded, isEmpty);
      expect(h.events.whereType<FocusDiscarded>(), hasLength(1));
    });

    test('pauses in "+5 min" add to the same session', () {
      final h = Harness(study)..start();
      h.tickAfter(const Duration(minutes: 1));
      h.pause();
      h.tickAfter(const Duration(minutes: 1));
      h.resume();
      h.runToEnd();
      h.extend();
      h.tickAfter(const Duration(minutes: 1));
      h.pause();
      h.tickAfter(const Duration(minutes: 2));
      h.resume();
      h.runToEnd();
      final e = h.events.whereType<FocusExtended>().single;
      expect(e.addedSeconds, 5 * 60);
      expect((e.pauses, e.pausedSeconds), (2, 3 * 60));
    });

    test('resume when not paused changes nothing', () {
      final h = Harness(study)..start();
      final before = h.state;
      h.resume();
      expect(h.state, same(before));
    });
  });

  group('auto-continue', () {
    test('focus, break and the next cycle follow on their own', () {
      final h = Harness(study)..start();
      h.autoTickAfter(const Duration(minutes: 25));
      expect(h.state.phase, TimerPhase.rest);
      expect(h.state.restKind, RestKind.short);
      expect(h.state.remaining(h.clock.now()), const Duration(minutes: 5));

      h.autoTickAfter(const Duration(minutes: 5));
      expect(h.state.phase, TimerPhase.focus);
      expect(h.state.cycle, 2);
      expect(h.state.remaining(h.clock.now()), const Duration(minutes: 25));
      expect(h.recorded, hasLength(1));
    });

    test('a closed app catches up, each segment at its own time', () {
      final h = Harness(study)..start();
      // 25 + 5 + 25 + 5 + 10 min into cycle 3.
      h.autoTickAfter(const Duration(minutes: 70));
      expect(h.state.phase, TimerPhase.focus);
      expect(h.state.cycle, 3);
      expect(h.state.remaining(h.clock.now()), const Duration(minutes: 15));
      final starts = [for (final r in h.recorded) r.start];
      final t0 = DateTime.utc(2026, 12, 4, 8);
      expect(starts, [t0, t0.add(const Duration(minutes: 30))]);
      expect(h.recorded.map((r) => r.sessionId).toSet(), hasLength(2));
    });

    test('the chain ends after the last cycle and its long break', () {
      final h = Harness(study)..start();
      h.autoTickAfter(const Duration(hours: 4));
      expect(h.recorded, hasLength(4));
      expect(h.state.phase, TimerPhase.idle);
      expect(h.state.cycle, 1);
      expect(h.state.restJustEnded, isTrue);
    });

    test('no break after the last cycle: stays on Good job', () {
      final h = Harness(reading)..start();
      h.autoTickAfter(const Duration(hours: 1));
      expect(h.recorded, hasLength(2));
      expect(h.state.phase, TimerPhase.focusDone);
      expect(h.state.cycle, 2);
    });

    test('short break 0: the next cycle starts right after', () {
      final h = Harness(study.copyWith(shortBreakMinutes: 0))..start();
      h.autoTickAfter(const Duration(minutes: 25));
      expect(h.state.phase, TimerPhase.focus);
      expect(h.state.cycle, 2);
    });

    test('exam mode: one cycle, then Good job', () {
      final h = Harness(study.copyWith(examMode: true))..start();
      h.autoTickAfter(const Duration(hours: 1));
      expect(h.recorded, hasLength(1));
      expect(h.state.phase, TimerPhase.focusDone);
    });

    test('a pause in auto mode still runs out first', () {
      final h = Harness(study)..start();
      h.tickAfter(const Duration(minutes: 20));
      h.pause();
      // 5 min pause, the last 5 min of focus, then 2 min into the break.
      h.autoTickAfter(const Duration(minutes: 12));
      expect(h.state.phase, TimerPhase.rest);
      expect(h.state.remaining(h.clock.now()), const Duration(minutes: 3));
      expect(h.recorded.single.pausedSeconds, 5 * 60);
    });
  });

  group('saved state', () {
    test('survives a round trip through JSON', () {
      final h = Harness(study)..start();
      h.runToEnd();
      h.startRest();
      final json = jsonDecode(jsonEncode(h.state.toJson()));
      expect(TimerState.fromJson(json as Map<String, Object?>), h.state);
    });

    test('a paused state survives too', () {
      final h = Harness(study)..start();
      h.tickAfter(const Duration(minutes: 3));
      h.pause();
      final json = jsonDecode(jsonEncode(h.state.toJson()));
      final back = TimerState.fromJson(json as Map<String, Object?>);
      expect(back, h.state);
      expect(back.isPaused, isTrue);
      expect(back.pauses, 1);
    });

    test('state saved by v0.3 (no pause fields) still loads', () {
      final h = Harness(study)..start();
      final json = h.state.toJson()
        ..['v'] = 1
        ..remove('pausedAt')
        ..remove('pauseUntil')
        ..remove('pauses')
        ..remove('pausedSeconds');
      final back = TimerState.fromJson(
        jsonDecode(jsonEncode(json)) as Map<String, Object?>,
      );
      expect(back, h.state);
      expect(back.isPaused, isFalse);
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
