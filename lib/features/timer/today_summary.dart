import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../domain/focus_session.dart';
import '../../theme/pomo_theme.dart';
import 'clock_text.dart';

/// "Hôm nay: 3 cycle · 1g 15m" under the timer (local calendar day).
class TodaySummary extends StatelessWidget {
  const TodaySummary({super.key, required this.scale});

  final double scale;

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    return ValueListenableBuilder<int>(
      valueListenable: services.timer.sessionsVersion,
      builder: (context, _, _) {
        final now = services.clock.now().toLocal();
        final from = DateTime(now.year, now.month, now.day);
        final to = DateTime(now.year, now.month, now.day + 1);
        final today = services.sessions.between(from.toUtc(), to.toUtc());
        final completed = today
            .where((s) => s.result == SessionResult.completed)
            .length;
        final seconds = today.fold<int>(0, (sum, s) => sum + s.focusedSeconds);
        final text = today.isEmpty
            ? 'Hôm nay chưa có phiên nào'
            : 'Hôm nay: $completed cycle · ${formatMinutes(seconds)} tập trung';
        return Padding(
          padding: EdgeInsets.only(top: 4 * scale),
          child: Text(
            text,
            key: const ValueKey('today-summary'),
            style: TextStyle(
              fontSize: 14 * scale,
              fontWeight: FontWeight.w700,
              color: context.pomo.textSecondary,
            ),
          ),
        );
      },
    );
  }
}
