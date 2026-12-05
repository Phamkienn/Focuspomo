import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pomo/features/timer/timer_screen.dart';

void main() {
  test('portrait stays as it was', () {
    final m = StageMetrics.of(const Size(384, 900));
    expect(m.landscape, isFalse);
    expect(m.digitsFont, closeTo(96 * 384 / 360, 0.01));
  });

  test('turned sideways, the clock fills the short side', () {
    // A Samsung phone on its side (top and bottom bars taken off).
    const phone = Size(832, 384);
    final m = StageMetrics.of(phone);
    expect(m.landscape, isTrue);
    // Before v0.7.0 it was laid out like portrait: 96 × 384/740 ≈ 50.
    expect(m.digitsFont, greaterThan(100));
    // Everything still fits: digits below the top, Start above the bottom.
    expect(m.idleY - m.digitsHeight / 2, greaterThanOrEqualTo(0));
    expect(m.startY + 28 * m.scale, lessThan(phone.height));
    expect(m.runY - m.digitsHeight * m.runDigits / 2, greaterThan(0));

    // An iPad on its side: much larger, but not without end.
    final ipad = StageMetrics.of(const Size(1180, 820));
    expect(ipad.digitsFont, greaterThan(180));
    expect(ipad.scale, lessThanOrEqualTo(2));
  });
}
