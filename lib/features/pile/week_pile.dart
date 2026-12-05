import 'package:flutter/widgets.dart';

import '../../app_services.dart';
import '../../core/dates.dart';
import '../../domain/focus_session.dart';
import 'tilt.dart';
import 'tomato_pile.dart';

/// This week's focus sessions as a [TomatoPile]: a happy tomato for each
/// finished session, a sad one for each session stopped early.
class WeekPile extends StatefulWidget {
  const WeekPile({
    super.key,
    required this.active,
    this.tilt = const NoTilt(),
    this.haptics = true,
    this.firstWeekday = DateTime.monday,
    this.dayStartHour = 0,
    this.dropDelay = const Duration(milliseconds: 800),
  });

  final bool active;
  final TiltSource tilt;
  final bool haptics;

  /// [DateTime.monday] … [DateTime.sunday].
  final int firstWeekday;

  /// A new day (and so a new week) starts at this hour.
  final int dayStartHour;

  /// New tomatoes wait this long after the pile shows (it slides back in
  /// when the timer returns to idle).
  final Duration dropDelay;

  @override
  State<WeekPile> createState() => _WeekPileState();
}

class _WeekPileState extends State<WeekPile> {
  List<PileTomato> _tomatoes = const [];
  (int, DateTime)? _loadedFor;

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    return ValueListenableBuilder<int>(
      valueListenable: services.timer.sessionsVersion,
      builder: (context, version, _) {
        final hour = widget.dayStartHour;
        final week = startOfWeek(
          logicalDay(services.clock.now().toLocal(), hour),
          firstWeekday: widget.firstWeekday,
        );
        final from = dayBegins(week, hour);
        // Read again only when sessions change or a new week starts.
        if (_loadedFor != (version, from)) {
          _loadedFor = (version, from);
          final to = dayBegins(addDays(week, 7), hour);
          _tomatoes = [
            for (final s in services.sessions.between(from.toUtc(), to.toUtc()))
              PileTomato(
                id: s.id,
                sad: s.result == SessionResult.stopped,
                focusedSeconds: s.focusedSeconds,
              ),
          ];
        }
        return TomatoPile(
          tomatoes: _tomatoes,
          active: widget.active,
          tilt: widget.tilt,
          haptics: widget.haptics,
          dropDelay: widget.dropDelay,
        );
      },
    );
  }
}
