import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/pomo_theme.dart';

/// Press and hold anywhere on [child] to stop: a thin bar fills up and the
/// action runs when it is full. Letting go early cancels. This guards
/// against stopping a focus cycle by accident.
class HoldToStop extends StatefulWidget {
  const HoldToStop({
    super.key,
    required this.label,
    required this.onStop,
    required this.child,
    this.holdFor = const Duration(milliseconds: 1500),
    this.scale = 1,
    this.haptics = true,
  });

  final String label;
  final VoidCallback onStop;
  final Widget child;
  final Duration holdFor;
  final double scale;

  /// A tick when the hold starts and a bump when it stops.
  final bool haptics;

  /// How tall the bar and the label under [child] are, so the screen can
  /// keep its own controls clear of them.
  static double bandHeight(BuildContext context, double scale) =>
      (6 + 10 + 22) * scale +
      MediaQuery.textScalerOf(context).scale(15 * scale) * _labelHeight;

  static const _labelHeight = 1.35;

  @override
  State<HoldToStop> createState() => _HoldToStopState();
}

class _HoldToStopState extends State<HoldToStop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _progress = AnimationController(
    vsync: this,
    duration: widget.holdFor,
    reverseDuration: const Duration(milliseconds: 250),
  )..addStatusListener(_onStatus);

  int _pointers = 0;

  @override
  void didUpdateWidget(HoldToStop oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Strict blocking turns on or off: a hold under way keeps its progress.
    _progress.duration = widget.holdFor;
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      if (widget.haptics) HapticFeedback.mediumImpact();
      _progress.value = 0;
      widget.onStop();
    }
  }

  void _down(PointerDownEvent _) {
    _pointers++;
    if (_pointers == 1) {
      if (widget.haptics) HapticFeedback.selectionClick();
      _progress.forward();
    }
  }

  void _up(PointerEvent _) {
    if (_pointers > 0) _pointers--;
    if (_pointers == 0 && _progress.isAnimating) _progress.reverse();
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final s = widget.scale;
    return Semantics(
      button: true,
      label: widget.label,
      onLongPress: widget.onStop,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: Column(
          children: [
            Expanded(child: widget.child),
            AnimatedBuilder(
              animation: _progress,
              builder: (context, _) {
                final holding = _progress.value > 0;
                return Column(
                  children: [
                    AnimatedOpacity(
                      opacity: holding ? 1 : 0,
                      duration: const Duration(milliseconds: 150),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(3 * s),
                        child: SizedBox(
                          width: 180 * s,
                          height: 6 * s,
                          child: LinearProgressIndicator(
                            value: _progress.value,
                            backgroundColor: c.holdTrack,
                            color: c.holdFill,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: 10 * s),
                    Text(
                      widget.label,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 15 * s,
                        height: HoldToStop._labelHeight,
                        fontWeight: FontWeight.w700,
                        color: holding
                            ? c.textPrimary.withValues(alpha: 0.85)
                            : c.textPrimary.withValues(alpha: 0.35),
                      ),
                    ),
                    SizedBox(height: 22 * s),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
