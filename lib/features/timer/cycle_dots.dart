import 'package:material_ui/material_ui.dart';

import '../../theme/pomo_theme.dart';
import '../../theme/tokens.dart';

/// Where the timer is in the chain: ● ● ◐ ○ (done, running, upcoming).
class CycleDots extends StatelessWidget {
  const CycleDots({
    super.key,
    required this.total,
    required this.done,
    this.current,
    this.size = 10,
  });

  final int total;

  /// Cycles already finished (filled).
  final int done;

  /// 1-based cycle that runs now or comes next (ringed), if any.
  final int? current;

  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return Semantics(
      label: 'Cycle ${current ?? done} trên $total',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 1; i <= total; i++)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: size * 0.3),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i <= done
                        ? PomoTokens.tomato
                        : i == current
                        ? PomoTokens.tomato.withValues(alpha: 0.25)
                        : Colors.transparent,
                    border: Border.all(
                      width: size * 0.16,
                      color: i <= done || i == current
                          ? PomoTokens.tomato
                          : c.textSecondary.withValues(alpha: 0.5),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
