/// "25:00", "04:59", "120:00": minutes may go past 59, seconds round up so
/// a fresh 25-minute timer shows 25:00 and the last second shows 00:01.
String formatClock(Duration d) {
  final micros = d.isNegative ? 0 : d.inMicroseconds;
  final seconds =
      (micros + Duration.microsecondsPerSecond - 1) ~/
      Duration.microsecondsPerSecond;
  final mm = (seconds ~/ 60).toString().padLeft(2, '0');
  final ss = (seconds % 60).toString().padLeft(2, '0');
  return '$mm:$ss';
}

/// "1g 5m", "45m", "0m" for statistics.
String formatMinutes(int totalSeconds) {
  final minutes = totalSeconds ~/ 60;
  if (minutes < 60) return '${minutes}m';
  final h = minutes ~/ 60, m = minutes % 60;
  return m == 0 ? '${h}g' : '${h}g ${m}m';
}
