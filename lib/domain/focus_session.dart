import 'package:flutter/foundation.dart';

enum SessionResult {
  /// Ran to the end: a happy tomato.
  completed,

  /// Stopped early with hold-to-stop: a sad (yellow) tomato.
  stopped,
}

/// One focus session, as stored on this device (and later in Notion).
@immutable
class FocusSession {
  const FocusSession({
    required this.id,
    required this.taskId,
    required this.taskName,
    required this.taskColor,
    required this.start,
    required this.end,
    required this.plannedSeconds,
    required this.focusedSeconds,
    required this.result,
    required this.cycle,
    required this.totalCycles,
    required this.device,
    this.pauses = 0,
    this.pausedSeconds = 0,
  });

  final String id;

  /// Null when the task was deleted later.
  final String? taskId;

  /// Snapshot, so history keeps its name and color.
  final String taskName;
  final int taskColor;

  /// UTC.
  final DateTime start;
  final DateTime end;

  final int plannedSeconds;
  final int focusedSeconds;
  final SessionResult result;
  final int cycle;
  final int totalCycles;

  /// android / ios / windows / test.
  final String device;

  /// Pauses for interruptions during the session, and their total length.
  /// [end] - [start] includes them; [focusedSeconds] does not.
  final int pauses;
  final int pausedSeconds;

  FocusSession copyWith({
    String? taskName,
    DateTime? end,
    int? focusedSeconds,
    int? pauses,
    int? pausedSeconds,
  }) {
    return FocusSession(
      id: id,
      taskId: taskId,
      taskName: taskName ?? this.taskName,
      taskColor: taskColor,
      start: start,
      end: end ?? this.end,
      plannedSeconds: plannedSeconds,
      focusedSeconds: focusedSeconds ?? this.focusedSeconds,
      result: result,
      cycle: cycle,
      totalCycles: totalCycles,
      device: device,
      pauses: pauses ?? this.pauses,
      pausedSeconds: pausedSeconds ?? this.pausedSeconds,
    );
  }

  /// The same session under another task id (each device has its own).
  FocusSession copyWithTaskId(String? taskId) => FocusSession(
    id: id,
    taskId: taskId,
    taskName: taskName,
    taskColor: taskColor,
    start: start,
    end: end,
    plannedSeconds: plannedSeconds,
    focusedSeconds: focusedSeconds,
    result: result,
    cycle: cycle,
    totalCycles: totalCycles,
    device: device,
    pauses: pauses,
    pausedSeconds: pausedSeconds,
  );

  @override
  bool operator ==(Object other) =>
      other is FocusSession &&
      other.id == id &&
      other.taskId == taskId &&
      other.taskName == taskName &&
      other.taskColor == taskColor &&
      other.start == start &&
      other.end == end &&
      other.plannedSeconds == plannedSeconds &&
      other.focusedSeconds == focusedSeconds &&
      other.result == result &&
      other.cycle == cycle &&
      other.totalCycles == totalCycles &&
      other.device == device &&
      other.pauses == pauses &&
      other.pausedSeconds == pausedSeconds;

  @override
  int get hashCode => Object.hash(
    id,
    taskId,
    taskName,
    taskColor,
    start,
    end,
    plannedSeconds,
    focusedSeconds,
    result,
    cycle,
    totalCycles,
    device,
    pauses,
    pausedSeconds,
  );

  @override
  String toString() =>
      'FocusSession($taskName ${focusedSeconds ~/ 60}m ${result.name})';
}
