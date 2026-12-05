import 'package:flutter/foundation.dart';

import '../../core/dates.dart';
import '../../domain/cycle_planner.dart';
import '../../domain/schedule.dart';
import 'notion_controller.dart';

/// A block of a Schedule session, as the calendar shows it.
@immutable
class PlannedBlock {
  const PlannedBlock({
    required this.name,
    required this.color,
    required this.done,
    required this.minutes,
    this.split,
    this.wholePage = false,
  });

  /// "Listening".
  final String name;

  /// The color of the tag it runs as; null while it has none.
  final int? color;

  /// Done here or in Notion.
  final bool done;

  /// Planned focus minutes (0 when the text gives none).
  final int minutes;

  /// How the timer would run it.
  final SplitOption? split;

  /// A page without to-dos (or whose to-dos were not read yet), run as one
  /// block.
  final bool wholePage;

  /// Minutes from its first Start to the end of its last cycle.
  int get wallMinutes => split?.wallMinutes ?? (minutes > 0 ? minutes : 25);
}

/// A block placed on the timeline before it is studied: at the time its
/// Due date gives, or (today) one after another from now.
@immutable
class PlanSlot {
  const PlanSlot({
    required this.day,
    required this.pageId,
    required this.label,
    required this.color,
    required this.start,
    required this.end,
    required this.detail,
    required this.fixed,
  });

  /// The calendar day (column) it belongs to.
  final DateTime day;
  final String pageId;
  final String label;
  final int? color;

  /// Local times.
  final DateTime start, end;

  /// "2×15m".
  final String detail;

  /// At the time set in Notion; otherwise an estimate from now.
  final bool fixed;

  @override
  bool operator ==(Object other) =>
      other is PlanSlot &&
      other.day == day &&
      other.pageId == pageId &&
      other.label == label &&
      other.color == color &&
      other.start == start &&
      other.end == end &&
      other.detail == detail &&
      other.fixed == fixed;

  @override
  int get hashCode =>
      Object.hash(day, pageId, label, color, start, end, detail, fixed);
}

/// The Schedule, day by day, for the calendar.
extension DayPlanning on NotionController {
  /// The study sessions due on [day], in Schedule order.
  List<ScheduleEntry> entriesOn(DateTime day) => [
    for (final e in entries)
      if (!e.isGoal && isSameDay(e.day, day)) e,
  ];

  /// Goals that run over [day].
  List<ScheduleEntry> goalsOn(DateTime day) => [
    for (final e in entries)
      if (e.isGoal && !day.isBefore(e.day) && !day.isAfter(e.endDay!)) e,
  ];

  /// The blocks of [e]: its to-dos, or the page as one block.
  List<PlannedBlock> blocksOf(ScheduleEntry e) {
    final allDone = finished(e);
    return [
      for (final b in e.blocks.isEmpty ? e.openBlocks : e.blocks)
        _planned(e, b, allDone),
    ];
  }

  PlannedBlock _planned(ScheduleEntry e, ScheduleBlock b, bool allDone) {
    final tag = tagFor(e, b);
    final split = tag == null ? null : splitFor(b, tag);
    return PlannedBlock(
      name: b.id == null ? e.title : b.name,
      color: tag?.colorValue,
      done: allDone || isDone(e, b),
      minutes: split?.focusTotal ?? b.minutes?.$2 ?? 0,
      split: split,
      wholePage: b.id == null,
    );
  }

  /// The blocks left on [day], placed on the timeline: those of a session
  /// with a time at that time; today's others one after another from
  /// [now]. Days gone by get none (what was done is there already).
  List<PlanSlot> slotsFor(
    DateTime day, {
    required DateTime now,
    required DateTime today,
  }) {
    if (day.isBefore(today)) return const [];
    final isToday = isSameDay(day, today);
    // From the next five minutes.
    var cursor = now
        .add(Duration(minutes: 5 - now.minute % 5))
        .copyWith(second: 0, millisecond: 0, microsecond: 0);
    final slots = <PlanSlot>[];
    for (final e in entriesOn(day)) {
      final at = e.at;
      final fixed = at != null && (!isToday || at.isAfter(now));
      if (!fixed && !isToday) continue;
      var t = fixed ? at : cursor;
      for (final b in blocksOf(e)) {
        if (b.done) continue;
        final end = t.add(Duration(minutes: b.wallMinutes));
        slots.add(
          PlanSlot(
            day: day,
            pageId: e.pageId,
            label: b.name,
            color: b.color,
            start: t,
            end: end,
            detail:
                b.split?.label ?? (b.minutes > 0 ? '${b.minutes}m' : '~25m'),
            fixed: fixed,
          ),
        );
        t = end.add(Duration(minutes: b.split?.breakMinutes ?? 5));
      }
      if (!fixed) cursor = t;
    }
    return slots;
  }
}
