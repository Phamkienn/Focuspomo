import 'package:material_ui/material_ui.dart';

import '../theme/pomo_theme.dart';

/// A round button with a soft fill, for the top corners of a screen.
class RoundIconButton extends StatelessWidget {
  const RoundIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.filled = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  /// White (or dark) fill for grey grouped screens; else a see-through chip.
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return Material(
      color: filled ? c.surface : c.chip,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: IconButton(
        icon: Icon(icon),
        color: c.textPrimary,
        disabledColor: c.textSecondary.withValues(alpha: 0.4),
        tooltip: tooltip,
        onPressed: onPressed,
      ),
    );
  }
}
