import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pomo/app.dart';
import 'package:pomo/features/timer/tomato_mascot.dart';

void main() {
  Future<void> pumpAt(WidgetTester tester, Size logical, double dpr) async {
    tester.view.physicalSize = logical * dpr;
    tester.view.devicePixelRatio = dpr;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const PomoApp());
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('shows the timer face', (tester) async {
    await pumpAt(tester, const Size(360, 780), 3);

    expect(find.text('25:00'), findsOneWidget);
    expect(find.text('Học tập'), findsOneWidget);
    expect(find.text('Bắt đầu'), findsOneWidget);
    expect(find.byType(TomatoMascot), findsOneWidget);
    expect(find.textContaining('Bản thử Phase 0'), findsOneWidget);
  });

  testWidgets('Start explains it is not ready yet', (tester) async {
    await pumpAt(tester, const Size(360, 780), 3);

    await tester.tap(find.text('Bắt đầu'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));

    expect(find.text('Bộ đếm giờ sẽ có ở Phase 1'), findsOneWidget);
  });

  // Window sizes of the three devices, plus a very small window.
  const sizes = <String, (Size, double)>{
    'Samsung phone': (Size(384, 832), 2.8125),
    'iPad portrait': (Size(820, 1180), 2),
    'iPad landscape': (Size(1180, 820), 2),
    'Windows window': (Size(400, 680), 1.5),
    'tiny window': (Size(300, 420), 1),
  };
  for (final MapEntry(key: name, value: (size, dpr)) in sizes.entries) {
    testWidgets('lays out without overflow: $name', (tester) async {
      await pumpAt(tester, size, dpr);
      expect(tester.takeException(), isNull);
      expect(find.text('25:00'), findsOneWidget);
    });
  }

  testWidgets('dark mode renders', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await pumpAt(tester, const Size(360, 780), 3);
    expect(tester.takeException(), isNull);
  });

  group('mascot motion', () {
    test('breath goes 0 → 1 → 0 twice per loop', () {
      expect(TomatoMascot.breathAt(0), closeTo(0, 1e-9));
      expect(TomatoMascot.breathAt(0.25), closeTo(1, 1e-9));
      expect(TomatoMascot.breathAt(0.5), closeTo(0, 1e-9));
      expect(TomatoMascot.breathAt(0.75), closeTo(1, 1e-9));
    });

    test('blinks once, briefly, near the end of the loop', () {
      expect(TomatoMascot.blinkAt(0.5), 0);
      expect(TomatoMascot.blinkAt(0.905), closeTo(1, 1e-9));
      expect(TomatoMascot.blinkAt(0.95), 0);
    });
  });
}
