import 'package:clock/clock.dart' as pkg;

/// Source of the current time. Tests use [FakeClock] to move time by hand.
abstract interface class Clock {
  /// Current time in UTC.
  DateTime now();
}

/// The real time. Reads `package:clock`, so widget tests (which fake time)
/// move it together with their timers.
class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime now() => pkg.clock.now().toUtc();
}

class FakeClock implements Clock {
  FakeClock(DateTime start) : _now = start.toUtc();

  DateTime _now;

  @override
  DateTime now() => _now;

  void advance(Duration by) => _now = _now.add(by);

  void set(DateTime to) => _now = to.toUtc();
}
