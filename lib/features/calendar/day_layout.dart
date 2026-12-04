import 'dart:math' as math;

import '../../domain/focus_session.dart';

/// A session's place in one day column of the calendar.
class PlacedSession {
  const PlacedSession({
    required this.session,
    required this.top,
    required this.bottom,
    required this.lane,
    required this.lanes,
  });

  final FocusSession session;

  /// Minutes from the start of the day, cut to the day.
  final double top;
  final double bottom;

  /// Overlapping sessions sit side by side: this one is in [lane] of
  /// [lanes].
  final int lane;
  final int lanes;
}

/// Places the sessions that touch the day [dayStart, dayEnd) (local times).
///
/// A session that crosses midnight shows on both days. Sessions shorter than
/// [minMinutes] still take that much room, so their blocks never cover each
/// other.
List<PlacedSession> layoutDay(
  Iterable<FocusSession> sessions,
  DateTime dayStart,
  DateTime dayEnd, {
  double minMinutes = 0,
}) {
  final dayMinutes = dayEnd.difference(dayStart).inSeconds / 60;
  final items = <({FocusSession session, double top, double bottom})>[];
  for (final s in sessions) {
    final start = s.start.toLocal(), end = s.end.toLocal();
    if (!end.isAfter(dayStart) || !start.isBefore(dayEnd)) continue;
    items.add((
      session: s,
      top: math.max(0, start.difference(dayStart).inSeconds / 60),
      bottom: math.min(dayMinutes, end.difference(dayStart).inSeconds / 60),
    ));
  }
  items.sort((a, b) {
    final byTop = a.top.compareTo(b.top);
    return byTop != 0 ? byTop : b.bottom.compareTo(a.bottom);
  });

  final placed = <PlacedSession>[];
  // A cluster is a run of sessions that overlap one another (on screen).
  final cluster =
      <(({FocusSession session, double top, double bottom}), int)>[];
  final laneEnds = <double>[];
  var clusterEnd = double.negativeInfinity;

  void close() {
    for (final (item, lane) in cluster) {
      placed.add(
        PlacedSession(
          session: item.session,
          top: item.top,
          bottom: item.bottom,
          lane: lane,
          lanes: laneEnds.length,
        ),
      );
    }
    cluster.clear();
    laneEnds.clear();
  }

  for (final item in items) {
    final shownEnd = math.max(item.bottom, item.top + minMinutes);
    if (item.top >= clusterEnd) close();
    var lane = laneEnds.indexWhere((end) => end <= item.top);
    if (lane < 0) {
      lane = laneEnds.length;
      laneEnds.add(shownEnd);
    } else {
      laneEnds[lane] = shownEnd;
    }
    cluster.add((item, lane));
    clusterEnd = math.max(clusterEnd, shownEnd);
  }
  close();
  return placed;
}
