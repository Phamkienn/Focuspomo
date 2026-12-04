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
import 'package:pomo/features/timer/tomato_mascot.dart';
import 'package:pomo/theme/tokens.dart';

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

  for (final MapEntry(key: name, value: (size, dpr, brightness))
      in shots.entries) {
    testWidgets('screenshot $name', (tester) async {
      tester.view.physicalSize = size * dpr;
      tester.view.devicePixelRatio = dpr;
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

      await tester.pumpWidget(const PomoApp());
      await tester.pump(const Duration(milliseconds: 300));
      await expectLater(
        find.byType(PomoApp),
        matchesGoldenFile('../docs/screenshots/$name.png'),
      );
    });
  }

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
