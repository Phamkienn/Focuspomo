import 'package:material_ui/material_ui.dart';

import '../theme/pomo_theme.dart';

/// Two spinning wheels, hours and minutes, with a band over the choice.
class TimeWheel extends StatefulWidget {
  const TimeWheel({
    super.key,
    required this.hour,
    required this.minute,
    required this.onChanged,
  });

  final int hour;
  final int minute;
  final void Function(int hour, int minute) onChanged;

  static const itemExtent = 38.0;

  @override
  State<TimeWheel> createState() => _TimeWheelState();
}

class _TimeWheelState extends State<TimeWheel> {
  late final _hours = FixedExtentScrollController(initialItem: widget.hour);
  late final _minutes = FixedExtentScrollController(initialItem: widget.minute);

  @override
  void didUpdateWidget(TimeWheel oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Follow changes made elsewhere (the wheels report their own).
    _follow(_hours, widget.hour, 24);
    _follow(_minutes, widget.minute, 60);
  }

  void _follow(FixedExtentScrollController c, int value, int count) {
    if (!c.hasClients || c.selectedItem % count == value) return;
    c.jumpToItem(c.selectedItem - c.selectedItem % count + value);
  }

  @override
  void dispose() {
    _hours.dispose();
    _minutes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return SizedBox(
      height: TimeWheel.itemExtent * 5,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            height: TimeWheel.itemExtent,
            margin: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: c.textSecondary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _wheel(
                _hours,
                24,
                (h) => widget.onChanged(h, _minutes.selectedItem % 60),
                'giờ',
              ),
              Text(
                ':',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: c.textPrimary,
                ),
              ),
              _wheel(
                _minutes,
                60,
                (m) => widget.onChanged(_hours.selectedItem % 24, m),
                'phút',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _wheel(
    FixedExtentScrollController controller,
    int count,
    ValueChanged<int> onSelected,
    String unit,
  ) {
    final c = context.pomo;
    return SizedBox(
      width: 76,
      child: Semantics(
        label: unit,
        child: ListWheelScrollView.useDelegate(
          controller: controller,
          itemExtent: TimeWheel.itemExtent,
          diameterRatio: 1.6,
          perspective: 0.004,
          physics: const FixedExtentScrollPhysics(),
          onSelectedItemChanged: (i) => onSelected(i % count),
          childDelegate: ListWheelChildLoopingListDelegate(
            children: [
              for (var i = 0; i < count; i++)
                Center(
                  child: Text(
                    i.toString().padLeft(2, '0'),
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: c.textPrimary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
