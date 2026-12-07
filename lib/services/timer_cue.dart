/// Something that just happened on the timer, for a short sound.
enum TimerCue {
  /// A focus starts: Start, next cycle, "+5 phút", or by itself.
  start,
  pause,
  resume,

  /// A focus or break was stopped before its end.
  stop,

  /// A focus cycle ran to its end.
  focusDone,

  /// The last cycle of the chain ran to its end.
  allDone,
  breakStart,

  /// A break ran out, or a pause did: back to work.
  breakOver;

  /// Time is up: the cues the notification would otherwise give.
  bool get alert => this == focusDone || this == allDone || this == breakOver;
}
