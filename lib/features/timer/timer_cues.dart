import '../../domain/timer_engine.dart';
import '../../services/timer_alerts.dart';

/// The sound for a step of the timer from [before] to [after], with the
/// step's [events]; null when nothing worth a sound happened.
TimerCue? timerCue(
  TimerState before,
  TimerState after,
  List<TimerEvent> events,
) {
  // Time's up first: a focus can end in the same tick as a pause.
  for (final event in events) {
    if (event case SegmentEnded(:final phase)) {
      if (phase == TimerPhase.rest) return TimerCue.breakOver;
      return before.isLastCycle ? TimerCue.allDone : TimerCue.focusDone;
    }
  }
  if (events.any((e) => e is PauseEnded)) return TimerCue.breakOver;

  final was = before.phase;
  switch (after.phase) {
    case TimerPhase.focus when was != TimerPhase.focus:
      return TimerCue.start;
    case TimerPhase.focus when !before.isPaused && after.isPaused:
      return TimerCue.pause;
    case TimerPhase.focus when before.isPaused && !after.isPaused:
      return TimerCue.resume;
    case TimerPhase.rest when was == TimerPhase.focusDone:
      return TimerCue.breakStart;
    case TimerPhase.idle when was == TimerPhase.focus || was == TimerPhase.rest:
      return TimerCue.stop;
    default:
      return null;
  }
}
