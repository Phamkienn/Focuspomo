import 'package:flutter_test/flutter_test.dart';
import 'package:pomo/domain/focus_session.dart';
import 'package:pomo/features/summary/summary_stats.dart';

FocusSession s(
  String id,
  DateTime start,
  int minutes, {
  String? taskId = 'study',
  String name = 'Học tập',
  bool stopped = false,
}) => FocusSession(
  id: id,
  taskId: taskId,
  taskName: name,
  taskColor: 0xFF029E4D,
  start: start.toUtc(),
  end: start.add(Duration(minutes: minutes)).toUtc(),
  plannedSeconds: 1500,
  focusedSeconds: minutes * 60,
  result: stopped ? SessionResult.stopped : SessionResult.completed,
  cycle: 1,
  totalCycles: 4,
  device: 'test',
);

void main() {
  final friday = DateTime(2026, 12, 4, 15, 20);

  group('Period', () {
    test('day, week and month around a day', () {
      final day = Period.of(SummarySpan.day, friday);
      expect(
        (day.from, day.to),
        (DateTime(2026, 12, 4), DateTime(2026, 12, 5)),
      );
      final week = Period.of(SummarySpan.week, friday);
      expect(week.from, DateTime(2026, 11, 30));
      expect(week.days, hasLength(7));
      final sunday = Period.of(
        SummarySpan.week,
        friday,
        firstWeekday: DateTime.sunday,
      );
      expect(sunday.from, DateTime(2026, 11, 29));
      expect(sunday.previous.from, DateTime(2026, 11, 22));
      final month = Period.of(SummarySpan.month, friday);
      expect((month.from, month.to), (DateTime(2026, 12), DateTime(2027)));
      expect(month.previous.days, hasLength(30));
      expect(month.next.from, DateTime(2027));
    });

    test('labels', () {
      final today = DateTime(2026, 12, 4);
      expect(Period.of(SummarySpan.day, today).label(today), 'Hôm nay, 4/12');
      expect(
        Period.of(SummarySpan.day, DateTime(2026, 12, 3)).label(today),
        'Hôm qua, 3/12',
      );
      expect(
        Period.of(SummarySpan.day, DateTime(2026, 12, 1)).label(today),
        'Thứ Ba, 1/12',
      );
      expect(
        Period.of(SummarySpan.week, today).label(today),
        'Tuần 49 · 30/11 – 6/12',
      );
      expect(
        Period.of(SummarySpan.month, today).label(today),
        'Tháng 12, 2026',
      );
    });
  });

  test('stats add up per task and per day', () {
    final stats = PeriodStats([
      s('a', DateTime(2026, 12, 3, 9), 25),
      s('b', DateTime(2026, 12, 4, 9), 25),
      s('c', DateTime(2026, 12, 4, 10), 10, stopped: true),
      s('d', DateTime(2026, 12, 4, 11), 50, taskId: null, name: 'Cũ'),
    ]);
    expect(stats.seconds, 110 * 60);
    expect((stats.completed, stats.stopped), (3, 1));
    expect(stats.tasks.map((t) => (t.name, t.seconds ~/ 60, t.completed)), [
      ('Học tập', 60, 2),
      ('Cũ', 50, 1),
    ]);
    expect(stats.secondsOn(DateTime(2026, 12, 4, 23)), 85 * 60);
    expect(stats.secondsOn(DateTime(2026, 12, 2)), 0);
  });

  test('percent change', () {
    expect(percentChange(120, 100), 20);
    expect(percentChange(85, 100), -15);
    expect(percentChange(50, 0), isNull);
  });

  test('a streak counts days in a row up to today', () {
    final today = DateTime(2026, 12, 4);
    final days = [
      DateTime(2026, 12, 1, 9),
      DateTime(2026, 12, 2, 9),
      DateTime(2026, 12, 3, 9),
      DateTime(2026, 12, 3, 14),
    ];
    expect(streak(days, today), 3, reason: 'today has none yet');
    expect(streak([...days, DateTime(2026, 12, 4, 8)], today), 4);
    expect(streak([DateTime(2026, 12, 2, 9)], today), 0);
    expect(streak([], today), 0);
  });

  test('grid steps keep to four lines', () {
    expect(gridStepMinutes(0), 15);
    expect(gridStepMinutes(50 * 60), 15);
    expect(gridStepMinutes(4 * 3600), 60);
    expect(gridStepMinutes(9 * 3600), 180);
  });
}
