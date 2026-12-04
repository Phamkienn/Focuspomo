import 'package:flutter_test/flutter_test.dart';
import 'package:pomo/core/dates.dart';
import 'package:pomo/core/formats.dart';
import 'package:pomo/domain/focus_session.dart';
import 'package:pomo/features/calendar/day_layout.dart';

FocusSession session(String id, DateTime start, int minutes) => FocusSession(
  id: id,
  taskId: null,
  taskName: 'Học tập',
  taskColor: 0xFF029E4D,
  start: start.toUtc(),
  end: start.add(Duration(minutes: minutes)).toUtc(),
  plannedSeconds: minutes * 60,
  focusedSeconds: minutes * 60,
  result: SessionResult.completed,
  cycle: 1,
  totalCycles: 1,
  device: 'test',
);

void main() {
  final day = DateTime(2026, 12, 4);
  final next = addDays(day, 1);

  group('layoutDay', () {
    test('one after another: each has the whole width', () {
      final placed = layoutDay(
        [
          session('a', DateTime(2026, 12, 4, 9), 25),
          session('b', DateTime(2026, 12, 4, 9, 30), 25),
        ],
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
        [
          session('a', DateTime(2026, 12, 4, 11), 50),
          session('b', DateTime(2026, 12, 4, 11, 20), 20),
          session('c', DateTime(2026, 12, 4, 13), 25),
        ],
        day,
        next,
      );
      expect(placed.map((p) => (p.session.id, p.lane, p.lanes)), [
        ('a', 0, 2),
        ('b', 1, 2),
        ('c', 0, 1),
      ]);
    });

    test('a session across midnight shows on both days', () {
      final late = session('a', DateTime(2026, 12, 4, 23, 50), 25);
      final today = layoutDay([late], day, next).single;
      expect((today.top, today.bottom), (1430.0, 1440.0));
      final tomorrow = layoutDay([late], next, addDays(next, 1)).single;
      expect((tomorrow.top, tomorrow.bottom), (0.0, 15.0));
      expect(layoutDay([late], addDays(day, -1), day), isEmpty);
    });

    test('tiny sessions keep room for their blocks', () {
      final placed = layoutDay(
        [
          session('a', DateTime(2026, 12, 4, 9), 1),
          session('b', DateTime(2026, 12, 4, 9, 5), 1),
        ],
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
