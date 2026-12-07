import 'package:flutter_test/flutter_test.dart';
import 'package:pomo/domain/timer_engine.dart';
import 'package:pomo/features/timer/timer_cues.dart';
import 'package:pomo/services/timer_alerts.dart';

void main() {
  const idle = TimerState(totalCycles: 4);
  const focus = TimerState(phase: TimerPhase.focus, totalCycles: 4);
  final paused = TimerState(
    phase: TimerPhase.focus,
    totalCycles: 4,
    pausedAt: DateTime.utc(2026, 12, 7, 9),
  );
  const done = TimerState(phase: TimerPhase.focusDone, totalCycles: 4);
  const rest = TimerState(phase: TimerPhase.rest, totalCycles: 4);

  test('each action has its sound', () {
    expect(timerCue(idle, focus, const []), TimerCue.start);
    expect(timerCue(focus, paused, const []), TimerCue.pause);
    expect(timerCue(paused, focus, const []), TimerCue.resume);
    expect(timerCue(focus, idle, const []), TimerCue.stop);
    expect(timerCue(done, rest, const []), TimerCue.breakStart);
    expect(timerCue(rest, idle, const []), TimerCue.stop);
    // Next cycle or "+5 phút" from the good-job card.
    expect(timerCue(done, focus, const []), TimerCue.start);
    // A countdown tick, or choosing another task: nothing.
    expect(timerCue(focus, focus, const []), isNull);
    expect(timerCue(idle, idle, const []), isNull);
  });

  test("time's up: a chime, a bigger one at the end of the chain", () {
    const ended = [SegmentEnded(TimerPhase.focus)];
    expect(timerCue(focus, done, ended), TimerCue.focusDone);
    const last = TimerState(phase: TimerPhase.focus, cycle: 4, totalCycles: 4);
    expect(timerCue(last, done, ended), TimerCue.allDone);
    // Auto-continue goes straight into the break: still the chime.
    expect(timerCue(focus, rest, ended), TimerCue.focusDone);

    const restEnded = [SegmentEnded(TimerPhase.rest)];
    expect(timerCue(rest, idle, restEnded), TimerCue.breakOver);
    expect(timerCue(rest, focus, restEnded), TimerCue.breakOver);
    expect(timerCue(paused, focus, const [PauseEnded()]), TimerCue.breakOver);
  });
}
