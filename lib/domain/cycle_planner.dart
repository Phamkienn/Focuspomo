import 'package:flutter/foundation.dart';

import 'task.dart';

/// One way to split a study block into focus cycles.
@immutable
class SplitOption {
  const SplitOption({
    required this.cycles,
    required this.focusMinutes,
    required this.breakMinutes,
    this.recommended = false,
  });

  final int cycles;
  final int focusMinutes;

  /// Short break between two cycles (0 = none).
  final int breakMinutes;

  /// The best option of the list (shown with a star).
  final bool recommended;

  int get breaks => cycles - 1;
  int get focusTotal => cycles * focusMinutes;

  /// Minutes from the first Start to the end of the last cycle.
  int get wallMinutes => focusTotal + breaks * breakMinutes;

  /// "2×15m".
  String get label => '$cycles×${focusMinutes}m';

  /// "2×15m + 1 nghỉ 5m = 35m".
  String get detail {
    if (breaks == 0 || breakMinutes == 0) return '$label = ${focusTotal}m';
    return '$label + $breaks nghỉ ${breakMinutes}m = ${wallMinutes}m';
  }

  SplitOption copyWith({bool? recommended}) => SplitOption(
    cycles: cycles,
    focusMinutes: focusMinutes,
    breakMinutes: breakMinutes,
    recommended: recommended ?? this.recommended,
  );

  @override
  bool operator ==(Object other) =>
      other is SplitOption &&
      other.cycles == cycles &&
      other.focusMinutes == focusMinutes &&
      other.breakMinutes == breakMinutes &&
      other.recommended == recommended;

  @override
  int get hashCode =>
      Object.hash(cycles, focusMinutes, breakMinutes, recommended);

  @override
  String toString() => '${recommended ? '⭐' : ''}$label';
}

/// Suggests how to split "Reading 30m" or "TOEIC 30-40m" into cycles.
abstract final class CyclePlanner {
  /// Shortest and longest cycle worth suggesting.
  static const minCycle = 10, maxCycle = 50;

  /// Cycle lengths are multiples of this.
  static const step = 5;

  /// Up to [limit] options, best first (marked [SplitOption.recommended]).
  ///
  /// - [minMinutes]..[maxMinutes] is the planned study time (a range or one
  ///   value). Both ends are rounded to 5 minutes.
  /// - [preferred] is the cycle length the user likes (usually 25).
  /// - [fitWithin]: a fixed slot length; focus plus breaks must fit in it.
  /// - [examMode]: a mock test is never split.
  static List<SplitOption> suggest({
    required int minMinutes,
    int? maxMinutes,
    int preferred = 25,
    int shortBreak = 5,
    int? fitWithin,
    bool examMode = false,
    int limit = 3,
  }) {
    var lo = _round(minMinutes);
    var hi = _round(maxMinutes ?? minMinutes);
    if (lo > hi) (lo, hi) = (hi, lo);
    final breakMinutes = shortBreak.clamp(0, PomoTask.maxShortBreak);

    if (examMode) {
      return [
        SplitOption(
          cycles: 1,
          focusMinutes: _fallback(hi, fitWithin),
          breakMinutes: breakMinutes,
          recommended: true,
        ),
      ];
    }

    final options = <SplitOption>[];
    for (final total in {lo, hi}) {
      for (var n = 1; n <= PomoTask.maxCycles; n++) {
        if (n > 1 && total < 25) break;
        if (total % n != 0) continue;
        final f = total ~/ n;
        if (f % step != 0 || f < minCycle || f > maxCycle) continue;
        final option = SplitOption(
          cycles: n,
          focusMinutes: f,
          breakMinutes: breakMinutes,
        );
        if (fitWithin != null && option.wallMinutes > fitWithin) continue;
        options.add(option);
      }
    }

    if (options.isEmpty) {
      return [
        SplitOption(
          cycles: 1,
          focusMinutes: _fallback(hi, fitWithin),
          breakMinutes: breakMinutes,
          recommended: true,
        ),
      ];
    }

    options.sort((a, b) {
      final byScore = (a.focusMinutes - preferred).abs().compareTo(
        (b.focusMinutes - preferred).abs(),
      );
      if (byScore != 0) return byScore;
      final byCycles = a.cycles.compareTo(b.cycles);
      if (byCycles != 0) return byCycles;
      return b.focusTotal.compareTo(a.focusTotal);
    });

    final top = options.take(limit).toList();
    top[0] = top[0].copyWith(recommended: true);
    return top;
  }

  /// Even split of [totalMinutes] into [cycles] (the user picked the count).
  static SplitOption splitEvenly({
    required int totalMinutes,
    required int cycles,
    int shortBreak = 5,
  }) {
    final n = cycles.clamp(PomoTask.minCycles, PomoTask.maxCycles);
    final f = (totalMinutes / n).round().clamp(
      PomoTask.minFocus,
      PomoTask.maxFocus,
    );
    return SplitOption(
      cycles: n,
      focusMinutes: f,
      breakMinutes: shortBreak.clamp(0, PomoTask.maxShortBreak),
    );
  }

  static int _round(int minutes) {
    final rounded = (minutes + 2) ~/ step * step;
    return rounded.clamp(PomoTask.minFocus, PomoTask.maxFocus * 4);
  }

  static int _fallback(int hi, int? fitWithin) {
    final total = fitWithin != null && fitWithin < hi ? fitWithin : hi;
    return total.clamp(PomoTask.minFocus, PomoTask.maxFocus);
  }
}
