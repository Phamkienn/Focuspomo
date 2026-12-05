import 'package:flutter_test/flutter_test.dart';
import 'package:pomo/core/dates.dart';
import 'package:pomo/core/formats.dart';
import 'package:pomo/domain/focus_session.dart';
import 'package:pomo/features/calendar/day_layout.dart';

FocusSession session(
  String id,
  DateTime start,
  int minutes, {
  String task = 'study',
  bool stopped = false,
}) => FocusSession(
  id: id,
  taskId: task,
  taskName: task == 'study' ? 'Học tập' : task,
  taskColor: 0xFF029E4D,
  start: start.toUtc(),
  end: start.add(Duration(minutes: minutes)).toUtc(),
  plannedSeconds: minutes * 60,
  focusedSeconds: minutes * 60,
  result: stopped ? SessionResult.stopped : SessionResult.completed,
  cycle: 1,
  totalCycles: 1,
  device: 'test',
);

/// Each session its own block.
List<SessionGroup> singles(List<FocusSession> sessions) => [
  for (final s in sessions) SessionGroup([s]),
];

/// The ids in each group.
List<List<String>> ids(List<SessionGroup> groups) => [
  for (final g in groups) [for (final s in g.sessions) s.id],
];

void main() {
  final day = DateTime(2026, 12, 4);
  final next = addDays(day, 1);

  group('groupSessions', () {
    test('a run of one task with short and long breaks is one group', () {
      final groups = groupSessions([
        session('c', DateTime(2026, 12, 4, 9, 0), 25),
        session('a', DateTime(2026, 12, 4, 8, 0), 25),
        session('b', DateTime(2026, 12, 4, 8, 30), 25),
        // A long break of 15 minutes.
        session('d', DateTime(2026, 12, 4, 9, 40), 25, stopped: true),
      ]);
      expect(ids(groups), [
        ['a', 'b', 'c', 'd'],
      ]);
      final g = groups.single;
      expect(g.start, DateTime(2026, 12, 4, 8).toUtc());
      expect(g.end, DateTime(2026, 12, 4, 10, 5).toUtc());
      expect(g.focusedSeconds, 100 * 60);
      expect((g.completed, g.stopped), (3, 1));
      expect(g.id, 'a');
    });

    test('a longer pause or another task starts a new block', () {
      final groups = groupSessions([
        session('a', DateTime(2026, 12, 4, 8, 0), 25),
        session('b', DateTime(2026, 12, 4, 8, 41), 25), // 16 minutes later
        session('c', DateTime(2026, 12, 4, 9, 10), 25, task: 'Đọc'),
        session('d', DateTime(2026, 12, 4, 9, 40), 25),
        session('e', DateTime(2026, 12, 4, 10, 10), 25),
      ]);
      expect(ids(groups), [
        ['a'],
        ['b'],
        ['c'],
        ['d', 'e'],
      ]);
    });

    test('overlapping sessions of one task join, of others do not', () {
      final groups = groupSessions([
        session('a', DateTime(2026, 12, 4, 11), 50),
        session('b', DateTime(2026, 12, 4, 11, 20), 20),
        session('c', DateTime(2026, 12, 4, 11, 30), 20, task: 'Đọc'),
      ]);
      expect(ids(groups), [
        ['a', 'b'],
        ['c'],
      ]);
      expect(groups.first.end, DateTime(2026, 12, 4, 11, 50).toUtc());
    });
  });

  group('layoutDay', () {
    test('one after another: each has the whole width', () {
      final placed = layoutDay(
        singles([
          session('a', DateTime(2026, 12, 4, 9), 25),
          session('b', DateTime(2026, 12, 4, 9, 30), 25),
        ]),
        day,
        next,
      );
      expect(placed.map((p) => (p.top, p.bottom, p.lane, p.lanes)), [
        (540.0, 565.0, 0, 1),
        (570.0, 595.0, 0, 1),
      ]);
    });

    test('overlapping sessions sit side by side', () {
      final placed = layoutDay(
        singles([
          session('a', DateTime(2026, 12, 4, 11), 50),
          session('b', DateTime(2026, 12, 4, 11, 20), 20),
          session('c', DateTime(2026, 12, 4, 13), 25),
        ]),
        day,
        next,
      );
      expect(placed.map((p) => (p.group.id, p.lane, p.lanes)), [
        ('a', 0, 2),
        ('b', 1, 2),
        ('c', 0, 1),
      ]);
    });

    test('a session across midnight shows on both days', () {
      final late = SessionGroup([
        session('a', DateTime(2026, 12, 4, 23, 50), 25),
      ]);
      final today = layoutDay([late], day, next).single;
      expect((today.top, today.bottom), (1430.0, 1440.0));
      final tomorrow = layoutDay([late], next, addDays(next, 1)).single;
      expect((tomorrow.top, tomorrow.bottom), (0.0, 15.0));
      expect(layoutDay([late], addDays(day, -1), day), isEmpty);
    });

    test('tiny sessions keep room for their blocks', () {
      final placed = layoutDay(
        singles([
          session('a', DateTime(2026, 12, 4, 9), 1),
          session('b', DateTime(2026, 12, 4, 9, 5), 1),
        ]),
        day,
        next,
        minMinutes: 18,
      );
      expect(placed.map((p) => (p.lane, p.lanes)), [(0, 2), (1, 2)]);
    });
  });

  group('dates', () {
    test('ISO week numbers', () {
      expect(isoWeekNumber(DateTime(2026, 12, 4)), 49);
      expect(isoWeekNumber(DateTime(2027, 1, 1)), 53);
      expect(isoWeekNumber(DateTime(2021, 1, 3)), 53);
      expect(isoWeekNumber(DateTime(2024, 12, 30)), 1);
      expect(isoWeekNumber(DateTime(2026, 1, 1)), 1);
    });

    test('days are whole calendar days', () {
      expect(addDays(DateTime(2026, 12, 31), 1), DateTime(2027, 1, 1));
      expect(addDays(DateTime(2026, 3, 1), -1), DateTime(2026, 2, 28));
      expect(startOfDay(DateTime(2026, 12, 4, 15, 20)), DateTime(2026, 12, 4));
      expect(isSameDay(DateTime(2026, 12, 4), DateTime(2026, 12, 4, 23)), true);
    });
  });

  group('formats', () {
    test('durations', () {
      expect(durationLong(1500), '25 phút');
      expect(durationLong(3600), '1 giờ');
      expect(durationLong(3900), '1 giờ 5 phút');
      expect(durationShort(1500), '25p');
      expect(durationShort(3600), '1h');
      expect(durationShort(3900), '1h05');
    });

    test('days and times', () {
      final friday = DateTime(2026, 12, 4, 9, 5);
      expect(weekdayShort(friday), 'T6');
      expect(weekdayLong(friday), 'Thứ Sáu');
      expect(weekdayShort(DateTime(2026, 12, 6)), 'CN');
      expect(dayMonth(friday), '4/12');
      expect(hourMinute(friday), '09:05');
    });
  });
}
