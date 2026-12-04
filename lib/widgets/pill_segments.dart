import 'package:material_ui/material_ui.dart';

import '../theme/pomo_theme.dart';

/// A pill-shaped segmented control: Ngày | Tuần | Tháng.
class PillSegments<T> extends StatelessWidget {
  const PillSegments({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.expanded = false,
  });

  final Map<T, String> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  /// Fill the width, all segments the same size.
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: ShapeDecoration(
        color: c.textSecondary.withValues(alpha: 0.12),
        shape: const StadiumBorder(),
      ),
      child: Row(
        mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
        children: [
          for (final MapEntry(key: value, value: label) in segments.entries)
            _segment(context, value, label),
        ],
      ),
    );
  }

  Widget _segment(BuildContext context, T value, String label) {
    final c = context.pomo;
    // A raised chip: white on light, a lighter grey on dark.
    final raised = Theme.of(context).brightness == Brightness.dark
        ? c.pill
        : c.surface;
    final segment = Semantics(
      selected: value == selected,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: ShapeDecoration(
            color: value == selected ? raised : Colors.transparent,
            shape: const StadiumBorder(),
            shadows: value == selected
                ? const [
                    BoxShadow(
                      color: Color(0x14000000),
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: value == selected ? c.textPrimary : c.textSecondary,
            ),
          ),
        ),
      ),
    );
    return expanded ? Expanded(child: segment) : segment;
  }
}
