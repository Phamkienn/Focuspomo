import 'package:flutter_test/flutter_test.dart';
import 'package:pomo/domain/cycle_planner.dart';

String show(List<SplitOption> options) => options.join(' · ');

void main() {
  group('CyclePlanner.suggest (examples from docs/PLAN.md)', () {
    test('Vocabulary 15-20m', () {
      expect(
        show(CyclePlanner.suggest(minMinutes: 15, maxMinutes: 20)),
        '⭐1×20m · 1×15m',
      );
    });

    test('Listening 10-15m', () {
      expect(
        show(CyclePlanner.suggest(minMinutes: 10, maxMinutes: 15)),
        '⭐1×15m · 1×10m',
      );
    });

    test('TOEIC 30-40m', () {
      expect(
        show(CyclePlanner.suggest(minMinutes: 30, maxMinutes: 40)),
        '⭐1×30m · 2×20m · 2×15m',
      );
    });

    test('Reading 30m', () {
      expect(
        show(CyclePlanner.suggest(minMinutes: 30)),
        '⭐1×30m · 2×15m · 3×10m',
      );
    });

    test('Reading 30m when the user likes 15m cycles', () {
      expect(
        show(CyclePlanner.suggest(minMinutes: 30, preferred: 15)),
        '⭐2×15m · 3×10m · 1×30m',
      );
    });

    test('mock test 120m in exam mode is never split', () {
      expect(
        show(CyclePlanner.suggest(minMinutes: 120, examMode: true)),
        '⭐1×120m',
      );
    });
  });

  group('CyclePlanner.suggest edge cases', () {
    test('100m of study becomes 25m cycles', () {
      final best = CyclePlanner.suggest(minMinutes: 100).first;
      expect(best.label, '4×25m');
      expect(best.wallMinutes, 100 + 3 * 5);
    });

    test('a range given backwards is swapped', () {
      expect(
        show(CyclePlanner.suggest(minMinutes: 40, maxMinutes: 30)),
        '⭐1×30m · 2×20m · 2×15m',
      );
    });

    test('odd minutes are rounded to 5', () {
      expect(show(CyclePlanner.suggest(minMinutes: 29)), contains('1×30m'));
      expect(show(CyclePlanner.suggest(minMinutes: 32)), contains('1×30m'));
    });

    test('a fixed slot only keeps splits whose breaks fit', () {
      // 30m in a 30m slot: 2×15m would need 35m with the break.
      expect(
        show(CyclePlanner.suggest(minMinutes: 30, fitWithin: 30)),
        '⭐1×30m',
      );
      expect(
        show(CyclePlanner.suggest(minMinutes: 30, fitWithin: 35)),
        '⭐1×30m · 2×15m',
      );
    });

    test('no break between cycles when the short break is 0', () {
      final option = CyclePlanner.suggest(
        minMinutes: 30,
        preferred: 15,
        shortBreak: 0,
      ).first;
      expect(option.wallMinutes, 30);
      expect(option.detail, '2×15m = 30m');
    });

    test('a block too short to split falls back to one cycle', () {
      expect(show(CyclePlanner.suggest(minMinutes: 5)), '⭐1×5m');
    });

    test('a block with no even split falls back to one cycle', () {
      expect(show(CyclePlanner.suggest(minMinutes: 55)), '⭐1×55m');
    });

    test('only the first option is recommended', () {
      final options = CyclePlanner.suggest(minMinutes: 30, maxMinutes: 40);
      expect(options.where((o) => o.recommended), hasLength(1));
      expect(options.first.recommended, isTrue);
    });

    test('detail text names breaks and total time', () {
      final option = CyclePlanner.suggest(minMinutes: 30, preferred: 15).first;
      expect(option.detail, '2×15m + 1 nghỉ 5m = 35m');
    });
  });

  group('CyclePlanner.splitEvenly', () {
    test('Reading 30m with 2 cycles', () {
      final option = CyclePlanner.splitEvenly(totalMinutes: 30, cycles: 2);
      expect(option.label, '2×15m');
      expect(option.breaks, 1);
    });

    test('keeps cycle length inside task limits', () {
      expect(
        CyclePlanner.splitEvenly(totalMinutes: 10, cycles: 4).focusMinutes,
        5,
      );
      expect(CyclePlanner.splitEvenly(totalMinutes: 50, cycles: 40).cycles, 12);
    });
  });
}
