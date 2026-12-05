/// Vietnamese text for times, days and durations.
library;

const _weekdayShort = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];
const _weekdayLong = [
  'Thứ Hai',
  'Thứ Ba',
  'Thứ Tư',
  'Thứ Năm',
  'Thứ Sáu',
  'Thứ Bảy',
  'Chủ Nhật',
];

/// T2 … T7, CN.
String weekdayShort(DateTime day) => _weekdayShort[day.weekday - 1];

/// Thứ Hai … Chủ Nhật.
String weekdayLong(DateTime day) => _weekdayLong[day.weekday - 1];

/// 4/12.
String dayMonth(DateTime day) => '${day.day}/${day.month}';

/// 09:05.
String hourMinute(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:'
    '${t.minute.toString().padLeft(2, '0')}';

/// 25 phút, 1 giờ, 1 giờ 5 phút.
String durationLong(int seconds) {
  final minutes = (seconds / 60).round();
  final h = minutes ~/ 60, m = minutes % 60;
  if (h == 0) return '$m phút';
  return m == 0 ? '$h giờ' : '$h giờ $m phút';
}

/// "Tạm dừng 2 lần · 4 phút", or null for a session never paused.
String? pausesNote(int pauses, int pausedSeconds) {
  if (pauses <= 0) return null;
  final minutes = (pausedSeconds / 60).round();
  final time = minutes == 0 ? 'dưới 1 phút' : durationLong(pausedSeconds);
  return 'Tạm dừng $pauses lần · $time';
}

/// 25p, 1h, 1h05: for small spaces.
String durationShort(int seconds) {
  final minutes = (seconds / 60).round();
  final h = minutes ~/ 60, m = minutes % 60;
  if (h == 0) return '${m}p';
  return m == 0 ? '${h}h' : '${h}h${m.toString().padLeft(2, '0')}';
}
