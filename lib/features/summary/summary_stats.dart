import 'dart:math' as math;

import '../../core/dates.dart';
import '../../core/formats.dart';
import '../../domain/focus_session.dart';

enum SummarySpan {
  day('Ngày'),
  week('Tuần'),
  month('Tháng');

  const SummarySpan(this.label);

  final String label;
}

/// A day, week or month: [from, to) in local time.
class Period {
  const Period._(this.span, this.from, this.to, this._firstWeekday);

  /// The period of [span] holding [day].
  factory Period.of(
    SummarySpan span,
    DateTime day, {
    int firstWeekday = DateTime.monday,
  }) {
    final from = switch (span) {
      SummarySpan.day => startOfDay(day),
      SummarySpan.week => startOfWeek(day, firstWeekday: firstWeekday),
      SummarySpan.month => DateTime(day.year, day.month),
    };
    final to = switch (span) {
      SummarySpan.day => addDays(from, 1),
      SummarySpan.week => addDays(from, 7),
      SummarySpan.month => DateTime(from.year, from.month + 1),
    };
    return Period._(span, from, to, firstWeekday);
  }

  final SummarySpan span;
  final DateTime from;
  final DateTime to;
  final int _firstWeekday;

  Period get previous =>
      Period.of(span, addDays(from, -1), firstWeekday: _firstWeekday);
  Period get next => Period.of(span, to, firstWeekday: _firstWeekday);

  bool contains(DateTime t) => !t.isBefore(from) && t.isBefore(to);

  /// Each day of the period, at midnight.
  List<DateTime> get days => [
    for (var d = from; d.isBefore(to); d = addDays(d, 1)) d,
  ];

  /// Hôm nay, 4/12 · Tuần 49 · 30/11 – 6/12 · Tháng 12, 2026.
  String label(DateTime today) => switch (span) {
    SummarySpan.day =>
      isSameDay(from, today)
          ? 'Hôm nay, ${dayMonth(from)}'
          : isSameDay(from, addDays(today, -1))
          ? 'Hôm qua, ${dayMonth(from)}'
          : '${weekdayLong(from)}, ${dayMonth(from)}',
    SummarySpan.week =>
      'Tuần ${isoWeekNumber(addDays(from, 3))} · '
          '${dayMonth(from)} – ${dayMonth(addDays(to, -1))}',
    SummarySpan.month => 'Tháng ${from.month}, ${from.year}',
  };

  /// "so với hôm qua" and so on, under a change in percent.
  String get comparedWith => switch (span) {
    SummarySpan.day => 'so với hôm trước',
    SummarySpan.week => 'so với tuần trước',
    SummarySpan.month => 'so với tháng trước',
  };

  @override
  bool operator ==(Object other) =>
      other is Period && other.span == span && other.from == from;

  @override
  int get hashCode => Object.hash(span, from);
}

/// Focus time and tomatoes of one task in a period.
class TaskShare {
  TaskShare({required this.key, required this.name, required this.color});

  final String key;
  final String name;
  final int color;
  int seconds = 0;
  int completed = 0;
  int stopped = 0;
}

/// What happened in a list of sessions.
class PeriodStats {
  PeriodStats(this.sessions, {String Function(FocusSession)? nameOf}) {
    final byKey = <String, TaskShare>{};
    for (final s in sessions) {
      seconds += s.focusedSeconds;
      final happy = s.result == SessionResult.completed;
      happy ? completed++ : stopped++;
      final key = s.taskId ?? 'name:${s.taskName}';
      final share = byKey[key] ??= TaskShare(
        key: key,
        name: nameOf?.call(s) ?? s.taskName,
        color: s.taskColor,
      );
      share.seconds += s.focusedSeconds;
      happy ? share.completed++ : share.stopped++;
      final day = startOfDay(s.start.toLocal());
      _byDay[day] = (_byDay[day] ?? 0) + s.focusedSeconds;
    }
    tasks = byKey.values.toList()
      ..sort((a, b) => b.seconds.compareTo(a.seconds));
  }

  final List<FocusSession> sessions;
  int seconds = 0;
  int completed = 0;
  int stopped = 0;

  /// Most focus time first.
  late final List<TaskShare> tasks;

  final _byDay = <DateTime, int>{};

  /// Focus time of sessions that started on [day].
  int secondsOn(DateTime day) => _byDay[startOfDay(day)] ?? 0;
}

/// Change in percent, or null when there is nothing to compare with.
int? percentChange(num current, num previous) =>
    previous <= 0 ? null : ((current - previous) * 100 / previous).round();

/// Days in a row, up to today, with at least one finished session. Today
/// still counts as part of the streak before its first session.
int streak(Iterable<DateTime> starts, DateTime today) {
  final days = {for (final t in starts) startOfDay(t.toLocal())};
  var day = startOfDay(today);
  if (!days.contains(day)) day = addDays(day, -1);
  var count = 0;
  while (days.contains(day)) {
    count++;
    day = addDays(day, -1);
  }
  return count;
}

/// A tidy step for the chart's grid lines, in minutes: at most 4 lines.
int gridStepMinutes(int maxSeconds) {
  final maxMinutes = math.max(1, (maxSeconds / 60).ceil());
  for (final step in const [15, 30, 60, 120, 180, 240, 360, 480, 720]) {
    if (maxMinutes / step <= 4) return step;
  }
  return 1440;
}
