import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pomo/app.dart';
import 'package:pomo/app_services.dart';
import 'package:pomo/features/settings/settings_controller.dart';
import 'package:pomo/features/settings/settings_screen.dart';
import 'package:pomo/theme/pomo_theme.dart';

import 'support/test_app.dart';

Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  late TestDevice device;
  AppServices? services;

  setUp(() => device = TestDevice());

  Future<AppServices> launch(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 780) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final opened = services = await device.open();
    await tester.pumpWidget(PomoApp(services: opened));
    await settle(tester);
    return opened;
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    services?.dispose();
    services = null;
  }

  Future<void> openSettings(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Cài đặt'));
    await settle(tester);
    expect(find.byType(SettingsScreen), findsOneWidget);
  }

  Brightness brightness(WidgetTester tester) =>
      Theme.of(tester.element(find.text('Giao diện'))).brightness;

  testWidgets('the menu button opens settings, the arrow goes back', (
    tester,
  ) async {
    await launch(tester);
    await openSettings(tester);
    expect(find.text('Khi hết giờ'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Đang chọn: Học tập'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(SettingsScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );

    await tester.tap(find.byTooltip('Về đồng hồ'));
    await settle(tester);
    expect(find.byType(SettingsScreen), findsNothing);
    expect(find.text('25:00'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a swipe to the right from the timer opens settings', (
    tester,
  ) async {
    await launch(tester);
    await tester.fling(find.text('25:00'), const Offset(300, 0), 1500);
    await settle(tester);
    expect(find.text('Khi hết giờ'), findsOneWidget);
    await close(tester);
  });

  testWidgets('dark mode applies at once and survives a restart', (
    tester,
  ) async {
    final app = await launch(tester);
    await openSettings(tester);
    expect(brightness(tester), Brightness.light);

    await tester.tap(find.text('Tối'));
    await settle(tester);
    expect(app.settings.value.themeMode, ThemeMode.dark);
    expect(brightness(tester), Brightness.dark);

    await close(tester);
    final again = await launch(tester);
    expect(again.settings.value.themeMode, ThemeMode.dark);
    await close(tester);
  });

  testWidgets('sound and vibration switches reach the alerts', (tester) async {
    final app = await launch(tester);
    await openSettings(tester);

    await tester.tap(find.text('Âm thanh'));
    await settle(tester);
    expect(app.settings.value.sound, isFalse);
    await tester.tap(find.byType(Switch).at(1)); // Rung nhẹ
    await settle(tester);
    expect(app.settings.value.haptics, isFalse);

    // Time's up while the app is open.
    await tester.tap(find.byTooltip('Về đồng hồ'));
    await settle(tester);
    await tester.tap(find.text('Bắt đầu'));
    await settle(tester);
    await tester.pump(const Duration(minutes: 25));
    await settle(tester);
    expect(device.alerts.rings, 1);
    expect(device.alerts.lastRing, (false, false));
    await close(tester);
  });

  testWidgets('the week can start on Sunday', (tester) async {
    final app = await launch(tester);
    await openSettings(tester);
    expect(find.text('Thứ Hai'), findsOneWidget);

    await tester.tap(find.text('Tuần bắt đầu từ'));
    await settle(tester);
    await tester.tap(find.text('Chủ Nhật').last);
    await settle(tester);
    expect(app.settings.value.firstWeekday, DateTime.sunday);
    expect(find.text('Chủ Nhật'), findsOneWidget);
    await close(tester);
  });

  testWidgets('no tilt switch where there is no tilt sensor', (tester) async {
    final app = await launch(tester); // the test host has no sensor
    await openSettings(tester);
    expect(find.text('Máy này không có cảm biến nghiêng'), findsOneWidget);
    await tester.tap(find.text('Lăn theo độ nghiêng'));
    await settle(tester);
    expect(app.settings.value.tilt, isTrue, reason: 'unchanged');
    await close(tester);
  });

  testWidgets('with a sensor the tilt switch works', (tester) async {
    final app = services = await device.open();
    await tester.pumpWidget(
      MaterialApp(
        theme: PomoTheme.light(),
        home: AppScope(
          services: app,
          child: SettingsScreen(onBack: () {}),
        ),
      ),
    );
    expect(find.text('Nghiêng máy, cà chua lăn theo'), findsOneWidget);
    await tester.tap(find.text('Lăn theo độ nghiêng'));
    await tester.pump();
    expect(app.settings.value.tilt, isFalse);
    await close(tester);
  });

  group('AppSettings', () {
    test('round-trips through JSON', () {
      const s = AppSettings(
        themeMode: ThemeMode.dark,
        sound: false,
        haptics: false,
        tilt: false,
        firstWeekday: DateTime.sunday,
      );
      expect(AppSettings.fromJson(s.toJson()), s);
    });

    test('anything unknown falls back to the defaults', () {
      expect(AppSettings.fromJson(null), const AppSettings());
      expect(
        AppSettings.fromJson({
          'theme': 'neon',
          'sound': 'yes',
          'firstWeekday': 3,
        }),
        const AppSettings(),
      );
    });
  });
}
