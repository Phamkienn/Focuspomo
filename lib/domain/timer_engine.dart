import 'package:flutter/foundation.dart';

import 'focus_session.dart';
import 'task.dart';

/// Where the timer is.
enum TimerPhase {
  /// Waiting for Start. [TimerState.cycle] is the next cycle to run.
  idle,

  /// A focus cycle (or a "+5 min" extension) is running.
  focus,

  /// A focus cycle just ended: "Good job" screen with break / +5 min / skip.
  focusDone,

  /// A break is running.
  rest,
}

enum RestKind { short, long }

/// The user's rules for running the timer (from Settings).
@immutable
class TimerRules {
  const TimerRules({
    this.maxPauses = 2,
    this.pauseMinutes = 5,
    this.autoContinue = false,
  });

  /// Pauses allowed in one focus session (0: no pausing).
  final int maxPauses;

  /// The longest pause; after it the countdown runs again by itself.
  final int pauseMinutes;

  /// A focus that ends goes straight into its break, and a break that ends
  /// straight into the next cycle.
  final bool autoContinue;

  Duration get maxPause => Duration(minutes: pauseMinutes);

  @override
  bool operator ==(Object other) =>
      other is TimerRules &&
      other.maxPauses == maxPauses &&
      other.pauseMinutes == pauseMinutes &&
      other.autoContinue == autoContinue;

  @override
  int get hashCode => Object.hash(maxPauses, pauseMinutes, autoContinue);
}

/// Everything needed to restore the timer after the app was closed.
///
/// Times are wall-clock (UTC), so the timer stays right while the app sleeps.
@immutable
class TimerState {
  const TimerState({
    this.phase = TimerPhase.idle,
    this.taskId,
    this.cycle = 1,
    this.totalCycles = 1,
    this.segmentStart,
    this.segmentLength = Duration.zero,
    this.restKind,
    this.sessionId,
    this.sessionStart,
    this.plannedSeconds = 0,
    this.extending = false,
    this.restJustEnded = false,
    this.pausedAt,
    this.pauseUntil,
    this.pauses = 0,
    this.pausedSeconds = 0,
  });

  final TimerPhase phase;
  final String? taskId;

  /// 1-based. In focus / focusDone / rest: the cycle that is running or just
  /// ended. In idle: the cycle that Start will run.
  final int cycle;
  final int totalCycles;

  /// Start and planned length of the running segment (focus, extension or break).
  final DateTime? segmentStart;
  final Duration segmentLength;
  final RestKind? restKind;

  /// The focus session being recorded.
  final String? sessionId;
  final DateTime? sessionStart;
  final int plannedSeconds;

  /// A "+5 min" extension of an already recorded session is running.
  final bool extending;

  /// Idle because a break ran out (UI says so).
  final bool restJustEnded;

  /// While a focus is paused: since when, and when it runs again by itself.
  /// The countdown stands still in between.
  final DateTime? pausedAt;
  final DateTime? pauseUntil;

  /// Pauses taken in this focus session, and their length so far.
  final int pauses;
  final int pausedSeconds;

  bool get isRunning => phase == TimerPhase.focus || phase == TimerPhase.rest;

  bool get isPaused => pausedAt != null;

  /// Time until a pause ends by itself (zero when not paused).
  Duration pauseLeft(DateTime now) {
    final until = pauseUntil;
    if (!isPaused || until == null || !now.isBefore(until)) {
      return Duration.zero;
    }
    return until.difference(now);
  }

  bool get isLastCycle => cycle >= totalCycles;

  DateTime? get segmentEnd => segmentStart?.add(segmentLength);

  /// Time left in the running segment (zero when not running). It stands
  /// still while paused.
  Duration remaining(DateTime now) {
    final end = segmentEnd;
    if (!isRunning || end == null) return Duration.zero;
    final left = end.difference(pausedAt ?? now);
    if (left.isNegative) return Duration.zero;
    return left > segmentLength ? segmentLength : left;
  }

  Duration elapsed(DateTime now) => segmentLength - remaining(now);

  TimerState copyWith({
    TimerPhase? phase,
    String? taskId,
    int? cycle,
    int? totalCycles,
    DateTime? segmentStart,
    Duration? segmentLength,
    RestKind? restKind,
    String? sessionId,
    DateTime? sessionStart,
    int? plannedSeconds,
    bool? extending,
    bool? restJustEnded,
    DateTime? pausedAt,
    DateTime? pauseUntil,
    int? pauses,
    int? pausedSeconds,
    bool unpause = false,
  }) {
    return TimerState(
      phase: phase ?? this.phase,
      taskId: taskId ?? this.taskId,
      cycle: cycle ?? this.cycle,
      totalCycles: totalCycles ?? this.totalCycles,
      segmentStart: segmentStart ?? this.segmentStart,
      segmentLength: segmentLength ?? this.segmentLength,
      restKind: restKind ?? this.restKind,
      sessionId: sessionId ?? this.sessionId,
      sessionStart: sessionStart ?? this.sessionStart,
      plannedSeconds: plannedSeconds ?? this.plannedSeconds,
      extending: extending ?? this.extending,
      restJustEnded: restJustEnded ?? this.restJustEnded,
      pausedAt: unpause ? null : pausedAt ?? this.pausedAt,
      pauseUntil: unpause ? null : pauseUntil ?? this.pauseUntil,
      pauses: pauses ?? this.pauses,
      pausedSeconds: pausedSeconds ?? this.pausedSeconds,
    );
  }

  /// Idle, ready to run [cycle] of [taskId].
  static TimerState idleAt({
    required String? taskId,
    required int cycle,
    required int totalCycles,
    bool restJustEnded = false,
  }) {
    return TimerState(
      taskId: taskId,
      cycle: cycle,
      totalCycles: totalCycles,
      restJustEnded: restJustEnded,
    );
  }

  Map<String, Object?> toJson() => {
    'v': 2,
    'phase': phase.name,
    'taskId': taskId,
    'cycle': cycle,
    'totalCycles': totalCycles,
    'segmentStart': segmentStart?.millisecondsSinceEpoch,
    'segmentLengthMs': segmentLength.inMilliseconds,
    'restKind': restKind?.name,
    'sessionId': sessionId,
    'sessionStart': sessionStart?.millisecondsSinceEpoch,
    'plannedSeconds': plannedSeconds,
    'extending': extending,
    'restJustEnded': restJustEnded,
    'pausedAt': pausedAt?.millisecondsSinceEpoch,
    'pauseUntil': pauseUntil?.millisecondsSinceEpoch,
    'pauses': pauses,
    'pausedSeconds': pausedSeconds,
  };

  /// Returns an idle state when [json] is missing or not understood.
  static TimerState fromJson(Map<String, Object?>? json) {
    // Version 1 had no pauses.
    if (json == null || (json['v'] != 1 && json['v'] != 2)) {
      return const TimerState();
    }
    try {
      DateTime? time(String key) {
        final ms = json[key] as int?;
        return ms == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
      }

      final phase = TimerPhase.values.byName(json['phase']! as String);
      final restName = json['restKind'] as String?;
      return TimerState(
        phase: phase,
        taskId: json['taskId'] as String?,
        cycle: json['cycle']! as int,
        totalCycles: json['totalCycles']! as int,
        segmentStart: time('segmentStart'),
        segmentLength: Duration(milliseconds: json['segmentLengthMs']! as int),
        restKind: restName == null ? null : RestKind.values.byName(restName),
        sessionId: json['sessionId'] as String?,
        sessionStart: time('sessionStart'),
        plannedSeconds: json['plannedSeconds']! as int,
        extending: json['extending']! as bool,
        restJustEnded: json['restJustEnded']! as bool,
        pausedAt: time('pausedAt'),
        pauseUntil: time('pauseUntil'),
        pauses: json['pauses'] as int? ?? 0,
        pausedSeconds: json['pausedSeconds'] as int? ?? 0,
      );
    } on Object {
      return const TimerState();
    }
  }

  @override
  bool operator ==(Object other) =>
      other is TimerState &&
      other.phase == phase &&
      other.taskId == taskId &&
      other.cycle == cycle &&
      other.totalCycles == totalCycles &&
      other.segmentStart == segmentStart &&
      other.segmentLength == segmentLength &&
      other.restKind == restKind &&
      other.sessionId == sessionId &&
      other.sessionStart == sessionStart &&
      other.plannedSeconds == plannedSeconds &&
      other.extending == extending &&
      other.restJustEnded == restJustEnded &&
      other.pausedAt == pausedAt &&
      other.pauseUntil == pauseUntil &&
      other.pauses == pauses &&
      other.pausedSeconds == pausedSeconds;

  @override
  int get hashCode => Object.hash(
    phase,
    taskId,
    cycle,
    totalCycles,
    segmentStart,
    segmentLength,
    restKind,
    sessionId,
    sessionStart,
    plannedSeconds,
    extending,
    restJustEnded,
    pausedAt,
    pauseUntil,
    pauses,
    pausedSeconds,
  );

  @override
  String toString() =>
      'TimerState(${phase.name}, cycle $cycle/$totalCycles, '
      '${segmentLength.inSeconds}s${extending ? ', extending' : ''}'
      '${isPaused ? ', paused' : ''})';
}

/// Something the app must react to (save a session, alert the user...).
sealed class TimerEvent {
  const TimerEvent();
}

/// A focus cycle ended: ran to the end, or was stopped after enough time.
final class FocusRecorded extends TimerEvent {
  const FocusRecorded({
    required this.sessionId,
    required this.taskId,
    required this.start,
    required this.end,
    required this.plannedSeconds,
    required this.focusedSeconds,
    required this.result,
    required this.cycle,
    required this.totalCycles,
    this.pauses = 0,
    this.pausedSeconds = 0,
  });

  final String sessionId;
  final String? taskId;
  final DateTime start;
  final DateTime end;
  final int plannedSeconds;
  final int focusedSeconds;
  final SessionResult result;
  final int cycle;
  final int totalCycles;
  final int pauses;
  final int pausedSeconds;
}

/// "+5 min" added time to an already recorded session.
final class FocusExtended extends TimerEvent {
  const FocusExtended({
    required this.sessionId,
    required this.newEnd,
    required this.addedSeconds,
    required this.pauses,
    required this.pausedSeconds,
  });

  final String sessionId;
  final DateTime newEnd;
  final int addedSeconds;

  /// The session's pauses so far, extension included.
  final int pauses;
  final int pausedSeconds;
}

/// Stopped too early to count (under [TimerEngine.minRecorded]).
final class FocusDiscarded extends TimerEvent {
  const FocusDiscarded();
}

/// A pause ran out and the countdown runs again (alert the user).
final class PauseEnded extends TimerEvent {
  const PauseEnded();
}

/// A running segment reached its end by itself (alert the user).
final class SegmentEnded extends TimerEvent {
  const SegmentEnded(this.phase);

  /// The phase that ended: focus or rest.
  final TimerPhase phase;
}

@immutable
class TimerStep {
  const TimerStep(this.state, [this.events = const []]);

  final TimerState state;
  final List<TimerEvent> events;
}

/// What auto-continue needs to start the next segment by itself.
class AutoContinue {
  const AutoContinue({
    required this.task,
    required this.newSessionId,
    this.taskFor,
  });

  final PomoTask task;
  final String Function() newSessionId;

  /// The task for each cycle, when cycles differ (a study session whose
  /// blocks have their own task and length). Without it, [task] runs every
  /// cycle.
  final PomoTask Function(int cycle)? taskFor;

  PomoTask at(int cycle) => taskFor?.call(cycle) ?? task;
}

/// The timer rules, as pure functions: (state, action, time) -> new state + events.
class TimerEngine {
  const TimerEngine({
    this.minRecorded = const Duration(minutes: 1),
    this.extendBy = const Duration(minutes: 5),
  });

  /// Focus stopped before this is not saved at all.
  final Duration minRecorded;

  /// Length of one "+ time" press on the Good Job screen.
  final Duration extendBy;

  /// Idle, showing [task]. Keeps the cycle position if the task did not change.
  TimerState select(TimerState s, PomoTask task) {
    if (s.phase != TimerPhase.idle) return s;
    final total = task.effectiveCycles;
    final sameTask = s.taskId == task.id;
    return TimerState.idleAt(
      taskId: task.id,
      cycle: sameTask ? s.cycle.clamp(1, total) : 1,
      totalCycles: total,
      restJustEnded: sameTask && s.restJustEnded,
    );
  }

  /// Back to cycle 1 (idle only).
  TimerState resetCycles(TimerState s) {
    if (s.phase != TimerPhase.idle) return s;
    return TimerState.idleAt(
      taskId: s.taskId,
      cycle: 1,
      totalCycles: s.totalCycles,
    );
  }

  /// Start the focus cycle shown in idle.
  TimerStep start(
    TimerState s,
    PomoTask task,
    DateTime now, {
    required String newSessionId,
  }) {
    if (s.phase != TimerPhase.idle) return TimerStep(s);
    final total = task.effectiveCycles;
    final cycle = s.taskId == task.id ? s.cycle.clamp(1, total) : 1;
    return TimerStep(_focus(task, cycle, now, newSessionId));
  }

  TimerState _focus(PomoTask task, int cycle, DateTime now, String sessionId) {
    final length = Duration(minutes: task.focusMinutes);
    return TimerState(
      phase: TimerPhase.focus,
      taskId: task.id,
      cycle: cycle,
      totalCycles: task.effectiveCycles,
      segmentStart: now,
      segmentLength: length,
      sessionId: sessionId,
      sessionStart: now,
      plannedSeconds: length.inSeconds,
    );
  }

  /// Hold-to-stop during focus (paused or not).
  TimerStep stopFocus(TimerState s, DateTime now) {
    if (s.phase != TimerPhase.focus) return TimerStep(s);
    if (s.isPaused) s = _resumed(s, now);
    final elapsed = s.elapsed(now);
    if (s.extending) {
      final next = s.copyWith(phase: TimerPhase.focusDone, extending: false);
      if (elapsed.inSeconds < 1 && s.pausedSeconds == 0) {
        return TimerStep(next);
      }
      return TimerStep(next, [
        FocusExtended(
          sessionId: s.sessionId!,
          newEnd: now,
          addedSeconds: elapsed.inSeconds,
          pauses: s.pauses,
          pausedSeconds: s.pausedSeconds,
        ),
      ]);
    }
    final idle = TimerState.idleAt(
      taskId: s.taskId,
      cycle: s.cycle,
      totalCycles: s.totalCycles,
    );
    if (elapsed < minRecorded) {
      return TimerStep(idle, const [FocusDiscarded()]);
    }
    return TimerStep(idle, [
      FocusRecorded(
        sessionId: s.sessionId!,
        taskId: s.taskId,
        start: s.sessionStart!,
        end: now,
        plannedSeconds: s.plannedSeconds,
        focusedSeconds: elapsed.inSeconds,
        result: SessionResult.stopped,
        cycle: s.cycle,
        totalCycles: s.totalCycles,
        pauses: s.pauses,
        pausedSeconds: s.pausedSeconds,
      ),
    ]);
  }

  /// Whether the running focus may pause now under [rules].
  bool canPause(TimerState s, PomoTask task, TimerRules rules) =>
      s.phase == TimerPhase.focus &&
      !s.isPaused &&
      !task.examMode &&
      rules.pauseMinutes > 0 &&
      s.pauses < rules.maxPauses;

  /// An interruption: the countdown stands still until [resume], or until
  /// the longest pause has passed. No sad tomato for it.
  TimerStep pause(TimerState s, PomoTask task, TimerRules rules, DateTime now) {
    if (!canPause(s, task, rules)) return TimerStep(s);
    return TimerStep(
      s.copyWith(
        pausedAt: now,
        pauseUntil: now.add(rules.maxPause),
        pauses: s.pauses + 1,
      ),
    );
  }

  /// Back to focus after a pause: the end moves later by the pause.
  TimerStep resume(TimerState s, DateTime now) {
    if (!s.isPaused) return TimerStep(s);
    return TimerStep(_resumed(s, now));
  }

  TimerState _resumed(TimerState s, DateTime at) {
    var paused = at.difference(s.pausedAt!);
    if (paused.isNegative) paused = Duration.zero;
    return s.copyWith(
      segmentStart: s.segmentStart!.add(paused),
      pausedSeconds: s.pausedSeconds + paused.inSeconds,
      unpause: true,
    );
  }

  /// Moves time forward to [now]: a pause that ran out ends, and running
  /// segments whose end has passed end, each at its own end time. With
  /// [auto] (auto-continue), the next break or cycle starts right away, so
  /// several segments can pass while the app was closed.
  TimerStep tick(TimerState s, DateTime now, {AutoContinue? auto}) {
    final events = <TimerEvent>[];
    var state = s;
    // Bounded: a chain has at most 12 cycles and their breaks.
    for (var i = 0; i < 64; i++) {
      if (state.isPaused) {
        final until = state.pauseUntil ?? state.pausedAt!;
        if (now.isBefore(until)) break;
        state = _resumed(state, until);
        events.add(const PauseEnded());
        continue;
      }
      final end = state.segmentEnd;
      if (!state.isRunning || end == null || now.isBefore(end)) break;
      final step = _endSegment(state, end, auto);
      state = step.state;
      events.addAll(step.events);
    }
    return identical(state, s) ? TimerStep(s) : TimerStep(state, events);
  }

  /// The running segment of [s] reached its [end].
  TimerStep _endSegment(TimerState s, DateTime end, AutoContinue? auto) {
    if (s.phase == TimerPhase.focus) {
      final done = s.copyWith(phase: TimerPhase.focusDone, extending: false);
      final events = <TimerEvent>[
        if (s.extending)
          FocusExtended(
            sessionId: s.sessionId!,
            newEnd: end,
            addedSeconds: s.segmentLength.inSeconds,
            pauses: s.pauses,
            pausedSeconds: s.pausedSeconds,
          )
        else
          FocusRecorded(
            sessionId: s.sessionId!,
            taskId: s.taskId,
            start: s.sessionStart!,
            end: end,
            plannedSeconds: s.plannedSeconds,
            focusedSeconds: s.segmentLength.inSeconds,
            result: SessionResult.completed,
            cycle: s.cycle,
            totalCycles: s.totalCycles,
            pauses: s.pauses,
            pausedSeconds: s.pausedSeconds,
          ),
        const SegmentEnded(TimerPhase.focus),
      ];
      if (auto == null) return TimerStep(done, events);
      // Straight into the break; with no break, into the next cycle. The
      // last cycle with nothing after it stays on "Good job".
      final task = auto.at(done.cycle);
      final kind = restAfter(done, task);
      if (kind != null) {
        return TimerStep(startRest(done, task, end).state, events);
      }
      if (done.isLastCycle) return TimerStep(done, events);
      return TimerStep(
        _focus(
          auto.at(done.cycle + 1),
          done.cycle + 1,
          end,
          auto.newSessionId(),
        ),
        events,
      );
    }

    // A break ran out: the next cycle (or the chain is over).
    const ended = [SegmentEnded(TimerPhase.rest)];
    if (auto != null && !s.isLastCycle) {
      return TimerStep(
        _focus(auto.at(s.cycle + 1), s.cycle + 1, end, auto.newSessionId()),
        ended,
      );
    }
    return TimerStep(_afterRest(s, restJustEnded: true), ended);
  }

  /// "+5 min" on the Good Job screen: keep focusing on the same session.
  TimerStep extend(TimerState s, DateTime now) {
    if (s.phase != TimerPhase.focusDone || s.sessionId == null) {
      return TimerStep(s);
    }
    return TimerStep(
      s.copyWith(
        phase: TimerPhase.focus,
        segmentStart: now,
        segmentLength: extendBy,
        extending: true,
      ),
    );
  }

  /// The break that follows the cycle that just ended, or null for none.
  RestKind? restAfter(TimerState s, PomoTask task) {
    if (task.examMode) return null;
    final last = s.cycle >= s.totalCycles;
    if (!last) {
      final long = s.cycle % task.longBreakAfter == 0;
      if (long && task.longBreakMinutes > 0) return RestKind.long;
      return task.shortBreakMinutes > 0 ? RestKind.short : null;
    }
    final longDue = s.totalCycles >= task.longBreakAfter;
    return longDue && task.longBreakMinutes > 0 ? RestKind.long : null;
  }

  static Duration restLength(RestKind kind, PomoTask task) => Duration(
    minutes: kind == RestKind.long
        ? task.longBreakMinutes
        : task.shortBreakMinutes,
  );

  /// Start the break after the cycle that just ended.
  TimerStep startRest(TimerState s, PomoTask task, DateTime now) {
    if (s.phase != TimerPhase.focusDone) return TimerStep(s);
    final kind = restAfter(s, task);
    if (kind == null) return TimerStep(_afterRest(s));
    return TimerStep(
      s.copyWith(
        phase: TimerPhase.rest,
        segmentStart: now,
        segmentLength: restLength(kind, task),
        restKind: kind,
        extending: false,
      ),
    );
  }

  /// Skip the break: start the next cycle now (or finish after the last one).
  /// [next]: the next cycle's task when it differs from [task].
  TimerStep skipRest(
    TimerState s,
    PomoTask task,
    DateTime now, {
    required String newSessionId,
    PomoTask? next,
  }) {
    if (s.phase != TimerPhase.focusDone) return TimerStep(s);
    if (s.isLastCycle) return finish(s);
    return TimerStep(_focus(next ?? task, s.cycle + 1, now, newSessionId));
  }

  /// End the run here, back to cycle 1.
  TimerStep finish(TimerState s) {
    if (s.phase == TimerPhase.focus) return TimerStep(s);
    return TimerStep(
      TimerState.idleAt(taskId: s.taskId, cycle: 1, totalCycles: s.totalCycles),
    );
  }

  /// Tap "Stop break".
  TimerStep stopRest(TimerState s) {
    if (s.phase != TimerPhase.rest) return TimerStep(s);
    return TimerStep(_afterRest(s));
  }

  TimerState _afterRest(TimerState s, {bool restJustEnded = false}) {
    final next = s.isLastCycle ? 1 : s.cycle + 1;
    return TimerState.idleAt(
      taskId: s.taskId,
      cycle: next,
      totalCycles: s.totalCycles,
      restJustEnded: restJustEnded,
    );
  }
}
