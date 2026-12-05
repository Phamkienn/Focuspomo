import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// How large the whole interface is drawn: "Cỡ giao diện" in Settings.
///
/// The app is laid out on a screen [UiScaleData.factor] times smaller and
/// then drawn [UiScaleData.factor] times larger, so text, buttons, icons and
/// the spaces between them all grow together, like zooming in.
@immutable
class UiScaleData {
  const UiScaleData({
    required this.factor,
    required this.auto,
    required this.max,
  });

  /// Settings choices in percent; 0 is "Tự động".
  static const choices = [0, 100, 115, 130, 150];

  /// Never lay the app out on a screen narrower than this: phone layouts
  /// are made for at least this much.
  static const minLogicalSide = 360.0;

  /// The factor in use.
  final double factor;

  /// What "Tự động" gives on this screen.
  final double auto;

  /// The largest factor this screen has room for.
  final double max;

  /// For the choice [percent] (0: automatic) on a screen of [size], before
  /// any scaling, on [platform].
  ///
  /// "Tự động" is 100% everywhere (v0.7.0): the timer grows with the screen
  /// by itself, in portrait and landscape (StageMetrics), so a tablet does
  /// not need the whole interface larger. [platform] is kept for callers.
  factory UiScaleData.resolve(int percent, Size size, TargetPlatform platform) {
    final side = size.shortestSide;
    final max = math.max(1.0, _floorTo5(side / minLogicalSide));
    const auto = 1.0;
    final wanted = percent <= 0 ? auto : percent / 100;
    return UiScaleData(factor: math.min(wanted, max), auto: auto, max: max);
  }

  static double _floorTo5(double k) => (k * 20).floorToDouble() / 20;

  /// 1.3 → "130%".
  static String percentText(double factor) => '${(factor * 100).round()}%';

  @override
  bool operator ==(Object other) =>
      other is UiScaleData &&
      other.factor == factor &&
      other.auto == auto &&
      other.max == max;

  @override
  int get hashCode => Object.hash(factor, auto, max);
}

/// Draws [child] at the size chosen in Settings ([percent], 0: automatic).
/// Put it above the Navigator, so dialogs, sheets and menus grow too.
class UiScale extends StatelessWidget {
  const UiScale({super.key, required this.percent, required this.child});

  final int percent;
  final Widget child;

  /// The scale in use, for the Settings screen.
  static UiScaleData of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_UiScaleScope>()?.data ??
      const UiScaleData(factor: 1, auto: 1, max: 1);

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final data = UiScaleData.resolve(percent, mq.size, defaultTargetPlatform);
    final k = data.factor;
    final size = mq.size / k;
    // The same widgets whatever the factor, so changing it keeps the
    // screens (and what is open on them) as they are.
    return _UiScaleScope(
      data: data,
      child: FittedBox(
        fit: BoxFit.fill,
        alignment: Alignment.topLeft,
        child: SizedBox.fromSize(
          size: size,
          child: MediaQuery(
            data: mq.copyWith(
              size: size,
              // Pictures are picked sharp enough for the larger drawing.
              devicePixelRatio: mq.devicePixelRatio * k,
              padding: mq.padding / k,
              viewPadding: mq.viewPadding / k,
              viewInsets: mq.viewInsets / k,
              systemGestureInsets: mq.systemGestureInsets / k,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _UiScaleScope extends InheritedWidget {
  const _UiScaleScope({required this.data, required super.child});

  final UiScaleData data;

  @override
  bool updateShouldNotify(_UiScaleScope old) => old.data != data;
}
