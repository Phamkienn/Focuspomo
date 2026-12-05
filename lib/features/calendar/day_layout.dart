import 'dart:math' as math;

import '../../domain/focus_session.dart';

/// Sessions of one task done back to back (a run of pomodoros and their
/// breaks): one block in the calendar.
class SessionGroup {
  SessionGroup(Iterable<FocusSession> sessions)
    : sessions = List.unmodifiable(sessions) {
    assert(this.sessions.isNotEmpty);
  }

  /// By start time.
  final List<FocusSession> sessions;

  FocusSession get first => sessions.first;
  FocusSession get last => sessions.last;
  bool get isSingle => sessions.length == 1;

  /// Stays the same when later sessions join the group.
  String get id => first.id;

  DateTime get start => first.start;
  DateTime get end =>
      sessions.map((s) => s.end).reduce((a, b) => a.isAfter(b) ? a : b);

  /// The latest name and color, in case the task changed in between.
  String get taskName => last.taskName;
  int get taskColor => last.taskColor;

  int get focusedSeconds =>
      sessions.fold(0, (sum, s) => sum + s.focusedSeconds);
  int get completed =>
      sessions.where((s) => s.result == SessionResult.completed).length;
  int get stopped => sessions.length - completed;
}

/// Merges back-to-back sessions of the same task: a session joins the group
/// before it when it starts at most [maxGap] after that group ends (a short
/// or a long break). A session of another task in between starts a new group.
List<SessionGroup> groupSessions(
  Iterable<FocusSession> sessions, {
  Duration maxGap = const Duration(minutes: 15),
}) {
  final sorted = [...sessions]..sort((a, b) => a.start.compareTo(b.start));
  final groups = <SessionGroup>[];
  var run = <FocusSession>[];
  DateTime? runEnd;
  for (final s in sorted) {
    if (run.isNotEmpty &&
        _sameTask(run.last, s) &&
        !s.start.isAfter(runEnd!.add(maxGap))) {
      run.add(s);
      if (s.end.isAfter(runEnd)) runEnd = s.end;
      continue;
    }
    if (run.isNotEmpty) groups.add(SessionGroup(run));
    run = [s];
    runEnd = s.end;
  }
  if (run.isNotEmpty) groups.add(SessionGroup(run));
  return groups;
}

bool _sameTask(FocusSession a, FocusSession b) =>
    a.taskId != null || b.taskId != null
    ? a.taskId == b.taskId
    : a.taskName == b.taskName;

/// A group's place in one day column of the calendar.
class PlacedGroup {
  const PlacedGroup({
    required this.group,
    required this.top,
    required this.bottom,
    required this.lane,
    required this.lanes,
  });

  final SessionGroup group;

  /// Minutes from the start of the day, cut to the day.
  final double top;
  final double bottom;

  /// Overlapping blocks sit side by side: this one is in [lane] of [lanes].
  final int lane;
  final int lanes;
}

/// Places the groups that touch the day [dayStart, dayEnd) (local times).
///
/// A group that crosses midnight shows on both days. Groups shorter than
/// [minMinutes] still take that much room, so their blocks never cover each
/// other.
List<PlacedGroup> layoutDay(
  Iterable<SessionGroup> groups,
  DateTime dayStart,
  DateTime dayEnd, {
  double minMinutes = 0,
}) {
  final dayMinutes = dayEnd.difference(dayStart).inSeconds / 60;
  final items = <({SessionGroup group, double top, double bottom})>[];
  for (final g in groups) {
    final start = g.start.toLocal(), end = g.end.toLocal();
    if (!end.isAfter(dayStart) || !start.isBefore(dayEnd)) continue;
    items.add((
      group: g,
      top: math.max(0, start.difference(dayStart).inSeconds / 60),
      bottom: math.min(dayMinutes, end.difference(dayStart).inSeconds / 60),
    ));
  }
  items.sort((a, b) {
    final byTop = a.top.compareTo(b.top);
    return byTop != 0 ? byTop : b.bottom.compareTo(a.bottom);
  });

  final placed = <PlacedGroup>[];
  // A cluster is a run of blocks that overlap one another (on screen).
  final cluster = <(({SessionGroup group, double top, double bottom}), int)>[];
  final laneEnds = <double>[];
  var clusterEnd = double.negativeInfinity;

  void close() {
    for (final (item, lane) in cluster) {
      placed.add(
        PlacedGroup(
          group: item.group,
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
