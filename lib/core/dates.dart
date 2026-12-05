/// Calendar math on local dates. Days are built from year, month and day
/// (never by adding 24 hours), so they stay right across daylight saving.
library;

/// Midnight at the start of [t]'s day.
DateTime startOfDay(DateTime t) => DateTime(t.year, t.month, t.day);

/// The day [t] counts for when a new day starts at [dayStartHour] o'clock:
/// with 4, 2:30 at night still belongs to the day before. At midnight.
DateTime logicalDay(DateTime t, [int dayStartHour = 0]) => dayStartHour == 0
    ? startOfDay(t)
    : startOfDay(
        DateTime(t.year, t.month, t.day, t.hour - dayStartHour, t.minute),
      );

/// When [day] begins if a new day starts at [dayStartHour] o'clock.
DateTime dayBegins(DateTime day, [int dayStartHour = 0]) =>
    DateTime(day.year, day.month, day.day, dayStartHour);

/// The day [days] after [day] (before when negative), at midnight.
DateTime addDays(DateTime day, int days) =>
    DateTime(day.year, day.month, day.day + days);

/// Midnight at the start of the week holding [now]. [firstWeekday] is
/// [DateTime.monday] or [DateTime.sunday].
DateTime startOfWeek(DateTime now, {int firstWeekday = DateTime.monday}) {
  final back = (now.weekday - firstWeekday) % 7;
  return DateTime(now.year, now.month, now.day - back);
}

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// ISO 8601 week number (weeks start on Monday; week 1 holds January 4).
int isoWeekNumber(DateTime day) {
  final d = startOfDay(day);
  // The Thursday of this week decides the year.
  final thursday = addDays(d, DateTime.thursday - d.weekday);
  final firstThursday = addDays(
    DateTime(thursday.year, 1, 4),
    DateTime.thursday - DateTime(thursday.year, 1, 4).weekday,
  );
  return 1 + (thursday.difference(firstThursday).inHours / (24 * 7)).round();
}
