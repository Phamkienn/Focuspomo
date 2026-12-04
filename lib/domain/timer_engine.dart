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

  bool get isRunning => phase == TimerPhase.focus || phase == TimerPhase.rest;

  bool get isLastCycle => cycle >= totalCycles;

  DateTime? get segmentEnd => segmentStart?.add(segmentLength);

  /// Time left in the running segment (zero when not running).
  Duration remaining(DateTime now) {
    final end = segmentEnd;
    if (!isRunning || end == null) return Duration.zero;
    final left = end.difference(now);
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
    'v': 1,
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
  };

  /// Returns an idle state when [json] is missing or not understood.
  static TimerState fromJson(Map<String, Object?>? json) {
    if (json == null || json['v'] != 1) return const TimerState();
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
      other.restJustEnded == restJustEnded;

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
  );

  @override
  String toString() =>
      'TimerState(${phase.name}, cycle $cycle/$totalCycles, '
      '${segmentLength.inSeconds}s${extending ? ', extending' : ''})';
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
}

/// "+5 min" added time to an already recorded session.
final class FocusExtended extends TimerEvent {
  const FocusExtended({
    required this.sessionId,
    required this.newEnd,
    required this.addedSeconds,
  });

  final String sessionId;
  final DateTime newEnd;
  final int addedSeconds;
}

/// Stopped too early to count (under [TimerEngine.minRecorded]).
final class FocusDiscarded extends TimerEvent {
  const FocusDiscarded();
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

  /// Hold-to-stop during focus.
  TimerStep stopFocus(TimerState s, DateTime now) {
    if (s.phase != TimerPhase.focus) return TimerStep(s);
    final elapsed = s.elapsed(now);
    if (s.extending) {
      final next = s.copyWith(phase: TimerPhase.focusDone, extending: false);
      if (elapsed.inSeconds < 1) return TimerStep(next);
      return TimerStep(next, [
        FocusExtended(
          sessionId: s.sessionId!,
          newEnd: now,
          addedSeconds: elapsed.inSeconds,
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
      ),
    ]);
  }

  /// Moves time forward: ends a running segment whose end time has passed.
  TimerStep tick(TimerState s, DateTime now) {
    final end = s.segmentEnd;
    if (!s.isRunning || end == null || now.isBefore(end)) return TimerStep(s);

    if (s.phase == TimerPhase.focus) {
      final done = s.copyWith(phase: TimerPhase.focusDone, extending: false);
      if (s.extending) {
        return TimerStep(done, [
          FocusExtended(
            sessionId: s.sessionId!,
            newEnd: end,
            addedSeconds: s.segmentLength.inSeconds,
          ),
          const SegmentEnded(TimerPhase.focus),
        ]);
      }
      return TimerStep(done, [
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
        ),
        const SegmentEnded(TimerPhase.focus),
      ]);
    }

    // A break ran out: ready for the next cycle (or the chain is over).
    return TimerStep(_afterRest(s, restJustEnded: true), const [
      SegmentEnded(TimerPhase.rest),
    ]);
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
  TimerStep skipRest(
    TimerState s,
    PomoTask task,
    DateTime now, {
    required String newSessionId,
  }) {
    if (s.phase != TimerPhase.focusDone) return TimerStep(s);
    if (s.isLastCycle) return finish(s);
    return TimerStep(_focus(task, s.cycle + 1, now, newSessionId));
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
