// Renders screenshots of the app for docs/screenshots and the app icon master.
// Not part of the normal test run. Regenerate with:
//
//   flutter test test_preview --update-goldens
//
@Tags(['preview'])
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pomo/app.dart';
import 'package:pomo/app_services.dart';
import 'package:pomo/features/timer/tomato_mascot.dart';
import 'package:pomo/theme/tokens.dart';

import '../test/support/test_app.dart';

Future<void> _loadFonts() async {
  final nunito = FontLoader('Nunito');
  for (final w in ['Regular', 'SemiBold', 'Bold', 'ExtraBold', 'Black']) {
    nunito.addFont(rootBundle.load('assets/fonts/Nunito-$w.ttf'));
  }
  await nunito.load();

  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  if (flutterRoot != null) {
    final icons = File(
      '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    if (icons.existsSync()) {
      final bytes = icons.readAsBytesSync();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
  }
}

void main() {
  setUpAll(_loadFonts);

  const shots = <String, (Size, double, Brightness)>{
    'phone-light': (Size(384, 832), 3, Brightness.light),
    'phone-dark': (Size(384, 832), 3, Brightness.dark),
    'ipad-landscape': (Size(1180, 820), 2, Brightness.light),
    'windows': (Size(400, 680), 1.5, Brightness.light),
  };

  Future<AppServices> launch(
    WidgetTester tester,
    Size size,
    double dpr,
    Brightness brightness,
  ) async {
    tester.view.physicalSize = size * dpr;
    tester.view.devicePixelRatio = dpr;
    tester.platformDispatcher.platformBrightnessTestValue = brightness;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final services = await TestDevice().open();
    await tester.pumpWidget(PomoApp(services: services));
    await tester.pump(const Duration(milliseconds: 400));
    return services;
  }

  Future<void> close(WidgetTester tester, AppServices services) async {
    await tester.pumpWidget(const SizedBox());
    services.dispose();
  }

  Future<void> shoot(String name) => expectLater(
    find.byType(PomoApp),
    matchesGoldenFile('../docs/screenshots/$name.png'),
  );

  for (final MapEntry(key: name, value: (size, dpr, brightness))
      in shots.entries) {
    testWidgets('screenshot $name', (tester) async {
      final services = await launch(tester, size, dpr, brightness);
      await shoot(name);
      await close(tester, services);
    });
  }

  // The focus flow on a phone: running, good job, break.
  testWidgets('screenshot phone flow', (tester) async {
    final services = await launch(
      tester,
      const Size(384, 832),
      3,
      Brightness.light,
    );
    await tester.tap(find.text('Bắt đầu'));
    await tester.pump();
    await tester.pump(const Duration(minutes: 7, seconds: 12));
    await tester.pump(const Duration(milliseconds: 400));
    await shoot('phone-focus');

    await tester.pump(const Duration(minutes: 18));
    await tester.pump(const Duration(milliseconds: 400));
    await shoot('phone-done');

    await tester.tap(find.text('Nghỉ ngắn 5 phút'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 48));
    await tester.pump(const Duration(milliseconds: 400));
    await shoot('phone-break');
    await close(tester, services);
  });

  testWidgets('screenshot phone tasks', (tester) async {
    final services = await launch(
      tester,
      const Size(384, 832),
      3,
      Brightness.light,
    );
    await tester.tap(find.text('Học tập'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await shoot('phone-task-picker');

    await tester.tap(find.text('Task mới'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.byType(EditableText).first, 'TOEIC Reading');
    await tester.enterText(find.byKey(const ValueKey('split-total')), '30-40');
    await tester.pump(const Duration(milliseconds: 400));
    final chip = find.byKey(const ValueKey('split-2×20m'));
    await tester.ensureVisible(chip);
    await tester.pump();
    await tester.tap(chip);
    await tester.pump(const Duration(milliseconds: 400));
    await shoot('phone-task-editor');
    await close(tester, services);
  });

  // 1024 x 1024 master for the launcher icons (see tool/make_icons.py).
  testWidgets('app icon master', (tester) async {
    tester.view.physicalSize = const Size(1024, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [PomoTokens.bgTop, Color(0xFFFFDDBF)],
            ),
          ),
          child: Padding(
            // Keep the tomato inside the adaptive-icon safe zone.
            padding: EdgeInsets.all(150),
            child: CustomPaint(painter: TomatoPainter(), size: Size.infinite),
          ),
        ),
      ),
    );
    await expectLater(
      find.byType(DecoratedBox).first,
      matchesGoldenFile('../tool/icon/icon_master.png'),
    );
  });

  // Foreground layer for Android adaptive icons (transparent background).
  testWidgets('adaptive icon foreground', (tester) async {
    tester.view.physicalSize = const Size(1024, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          child: Padding(
            padding: EdgeInsets.all(250),
            child: CustomPaint(painter: TomatoPainter(), size: Size.infinite),
          ),
        ),
      ),
    );
    await expectLater(
      find.byType(RepaintBoundary).first,
      matchesGoldenFile('../tool/icon/icon_foreground.png'),
    );
  });
}
