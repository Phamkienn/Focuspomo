import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pomo/widgets/ui_scale.dart';

void main() {
  group('how large', () {
    UiScaleData resolve(
      int percent,
      Size size, [
      TargetPlatform platform = TargetPlatform.iOS,
    ]) => UiScaleData.resolve(percent, size, platform);

    test('automatic is larger on tablets, by their size', () {
      expect(resolve(0, const Size(820, 1180)).factor, 1.3); // iPad
      expect(resolve(0, const Size(1180, 820)).factor, 1.3); // turned
      expect(resolve(0, const Size(744, 1133)).factor, 1.2); // iPad mini
      expect(resolve(0, const Size(1032, 1376)).factor, 1.5); // iPad Pro 13"
      expect(
        resolve(0, const Size(800, 1280), TargetPlatform.android).factor,
        1.3,
      );
    });

    test('automatic leaves phones and desktop windows as they are', () {
      expect(
        resolve(0, const Size(384, 832), TargetPlatform.android).factor,
        1,
      );
      expect(
        resolve(0, const Size(1280, 800), TargetPlatform.windows).factor,
        1,
      );
    });

    test('a chosen size, as far as the screen has room', () {
      expect(resolve(100, const Size(820, 1180)).factor, 1);
      expect(resolve(150, const Size(820, 1180)).factor, 1.5);
      expect(
        resolve(130, const Size(1280, 800), TargetPlatform.windows).factor,
        1.3,
      );
      // A phone: never laid out narrower than 360.
      final phone = resolve(150, const Size(384, 832), TargetPlatform.android);
      expect(phone.factor, 1.05);
      expect(phone.max, 1.05);
      expect(resolve(130, const Size(300, 420)).factor, 1);
    });
  });

  testWidgets('everything is laid out smaller and drawn larger', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Size? seen;
    var taps = 0;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: UiScale(
          percent: 125,
          child: Builder(
            builder: (context) {
              seen = MediaQuery.sizeOf(context);
              return Stack(
                children: [
                  Positioned(
                    left: 100,
                    top: 100,
                    width: 40,
                    height: 40,
                    child: GestureDetector(
                      key: const Key('button'),
                      onTap: () => taps++,
                      child: const ColoredBox(color: Color(0xFFFF8F3D)),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
    expect(seen, const Size(800, 640));
    final rect = tester.getRect(find.byKey(const Key('button')));
    expect(rect, const Rect.fromLTWH(125, 125, 50, 50));
    await tester.tapAt(const Offset(170, 170)); // inside only when scaled
    expect(taps, 1);
  });
}
