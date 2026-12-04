import 'package:flutter/widgets.dart';

import '../../app_services.dart';
import '../../domain/focus_session.dart';
import 'tilt.dart';
import 'tomato_pile.dart';

/// Midnight (local time) at the start of the week that holds [now].
DateTime startOfWeek(DateTime now, {int firstWeekday = DateTime.monday}) {
  final back = (now.weekday - firstWeekday) % 7;
  return DateTime(now.year, now.month, now.day - back);
}

/// This week's focus sessions as a [TomatoPile]: a happy tomato for each
/// finished session, a sad one for each session stopped early.
class WeekPile extends StatefulWidget {
  const WeekPile({
    super.key,
    required this.active,
    this.tilt = const NoTilt(),
    this.haptics = true,
    this.firstWeekday = DateTime.monday,
    this.dropDelay = const Duration(milliseconds: 800),
  });

  final bool active;
  final TiltSource tilt;
  final bool haptics;

  /// [DateTime.monday] … [DateTime.sunday].
  final int firstWeekday;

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
        final from = startOfWeek(
          services.clock.now().toLocal(),
          firstWeekday: widget.firstWeekday,
        );
        // Read again only when sessions change or a new week starts.
        if (_loadedFor != (version, from)) {
          _loadedFor = (version, from);
          final to = DateTime(from.year, from.month, from.day + 7);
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
