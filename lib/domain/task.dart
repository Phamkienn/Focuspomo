import 'package:flutter/foundation.dart';

/// A task the user focuses on, e.g. "Study Digital Subject: 4 cycles x 25m".
@immutable
class PomoTask {
  const PomoTask({
    required this.id,
    required this.name,
    required this.colorValue,
    this.focusMinutes = 25,
    this.cycles = 4,
    this.shortBreakMinutes = 5,
    this.longBreakMinutes = 15,
    this.longBreakAfter = 4,
    this.examMode = false,
    this.blockApps = true,
    this.sortOrder = 0,
  });

  static const minFocus = 5, maxFocus = 180;
  static const minCycles = 1, maxCycles = 12;
  static const maxShortBreak = 30, maxLongBreak = 60;
  static const minLongBreakAfter = 2, maxLongBreakAfter = 8;

  final String id;
  final String name;

  /// ARGB color, one of PomoTokens.tagPalette.
  final int colorValue;

  /// Length of one focus cycle.
  final int focusMinutes;

  /// Focus cycles in one run of this task.
  final int cycles;

  /// 0 = no break between cycles.
  final int shortBreakMinutes;
  final int longBreakMinutes;

  /// A long break comes after every [longBreakAfter] cycles.
  final int longBreakAfter;

  /// Mock tests: one cycle, never split, no breaks.
  final bool examMode;

  /// Distracting apps are blocked while this task's focus runs (Samsung and
  /// Windows, with a block list set up). Off for e.g. "Thư giãn".
  final bool blockApps;

  final int sortOrder;

  /// Cycles that really run ([examMode] forces one).
  int get effectiveCycles => examMode ? 1 : cycles;

  int get totalFocusMinutes => focusMinutes * effectiveCycles;

  PomoTask copyWith({
    String? name,
    int? colorValue,
    int? focusMinutes,
    int? cycles,
    int? shortBreakMinutes,
    int? longBreakMinutes,
    int? longBreakAfter,
    bool? examMode,
    bool? blockApps,
    int? sortOrder,
  }) {
    return PomoTask(
      id: id,
      name: name ?? this.name,
      colorValue: colorValue ?? this.colorValue,
      focusMinutes: focusMinutes ?? this.focusMinutes,
      cycles: cycles ?? this.cycles,
      shortBreakMinutes: shortBreakMinutes ?? this.shortBreakMinutes,
      longBreakMinutes: longBreakMinutes ?? this.longBreakMinutes,
      longBreakAfter: longBreakAfter ?? this.longBreakAfter,
      examMode: examMode ?? this.examMode,
      blockApps: blockApps ?? this.blockApps,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  /// Keeps every number inside its allowed range.
  PomoTask normalized() {
    return copyWith(
      name: name.trim().isEmpty ? 'Task' : name.trim(),
      focusMinutes: focusMinutes.clamp(minFocus, maxFocus),
      cycles: cycles.clamp(minCycles, maxCycles),
      shortBreakMinutes: shortBreakMinutes.clamp(0, maxShortBreak),
      longBreakMinutes: longBreakMinutes.clamp(0, maxLongBreak),
      longBreakAfter: longBreakAfter.clamp(
        minLongBreakAfter,
        maxLongBreakAfter,
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PomoTask &&
      other.id == id &&
      other.name == name &&
      other.colorValue == colorValue &&
      other.focusMinutes == focusMinutes &&
      other.cycles == cycles &&
      other.shortBreakMinutes == shortBreakMinutes &&
      other.longBreakMinutes == longBreakMinutes &&
      other.longBreakAfter == longBreakAfter &&
      other.examMode == examMode &&
      other.blockApps == blockApps &&
      other.sortOrder == sortOrder;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    colorValue,
    focusMinutes,
    cycles,
    shortBreakMinutes,
    longBreakMinutes,
    longBreakAfter,
    examMode,
    blockApps,
    sortOrder,
  );

  @override
  String toString() => 'PomoTask($name, ${focusMinutes}m x $cycles)';
}
