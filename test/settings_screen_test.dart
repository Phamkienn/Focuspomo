import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pomo/app.dart';
import 'package:pomo/app_services.dart';
import 'package:pomo/domain/timer_engine.dart';
import 'package:pomo/features/home/home_shell.dart';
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

  Future<AppServices> launch(
    WidgetTester tester, {
    Size size = const Size(360, 780),
  }) async {
    tester.view.physicalSize = size * 3;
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

  /// Scrolls the settings list until [finder] shows.
  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      120,
      scrollable: find
          .descendant(
            of: find.byType(SettingsScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    // Into the middle, clear of the edges.
    await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
    await tester.pump();
  }

  Brightness brightness(WidgetTester tester) =>
      Theme.of(tester.element(find.text('Giao diện'))).brightness;

  testWidgets('the menu button opens settings, the arrow goes back', (
    tester,
  ) async {
    await launch(tester);
    await openSettings(tester);
    expect(find.text('Giao diện'), findsOneWidget);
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
    expect(find.text('Giao diện'), findsOneWidget);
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

  testWidgets('an iPad keeps the normal size, and can be resized', (
    tester,
  ) async {
    Size laidOut() => MediaQuery.sizeOf(tester.element(find.byType(HomeShell)));

    // "Tự động" no longer blows the whole interface up on a tablet: only the
    // clock grows with the screen (see StageMetrics).
    final app = await launch(tester, size: const Size(820, 1180));
    expect(laidOut(), const Size(820, 1180));
    await openSettings(tester);
    await reveal(tester, find.text('Cỡ giao diện'));
    expect(
      find.text('100%; đồng hồ tự to theo màn hình, cả khi xoay ngang'),
      findsOneWidget,
    );

    // A larger size by hand still works.
    await tester.tap(find.text('Cỡ giao diện'));
    await settle(tester);
    await tester.tap(find.text('130%').last);
    await settle(tester);
    expect(app.settings.value.uiScale, 130);
    expect(laidOut().width, closeTo(820 / 1.3, 0.01));
    // Still on Settings: changing the size keeps the screens as they were.
    expect(find.text('Cỡ giao diện'), findsOneWidget);

    await close(tester);
    final again = await launch(tester, size: const Size(820, 1180));
    expect(again.settings.value.uiScale, 130);
    expect(laidOut().width, closeTo(820 / 1.3, 0.01));
    await close(tester);
  });

  testWidgets('a phone has no room for a larger interface', (tester) async {
    final app = await launch(tester);
    app.settings.update((s) => s.copyWith(uiScale: 150));
    await settle(tester);
    expect(
      MediaQuery.sizeOf(tester.element(find.byType(HomeShell))),
      const Size(360, 780),
    );
    await openSettings(tester);
    await reveal(tester, find.text('Cỡ giao diện'));
    expect(find.text('Màn hình này chỉ đủ chỗ đến 100%'), findsOneWidget);
    await close(tester);
  });

  testWidgets('sound and vibration switches reach the alerts', (tester) async {
    final app = await launch(tester);
    await openSettings(tester);

    await reveal(tester, find.text('Âm thanh'));
    await tester.tap(find.text('Âm thanh'));
    await settle(tester);
    expect(app.settings.value.sound, isFalse);
    await tester.tap(find.text('Rung nhẹ'));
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
    await reveal(tester, find.text('Thứ Hai'));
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
    await reveal(tester, find.text('Máy này không có cảm biến nghiêng'));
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
    await reveal(tester, find.text('Nghiêng máy, cà chua lăn theo'));
    expect(find.text('Nghiêng máy, cà chua lăn theo'), findsOneWidget);
    await tester.tap(find.text('Lăn theo độ nghiêng'));
    await tester.pump();
    expect(app.settings.value.tilt, isFalse);
    await close(tester);
  });

  testWidgets('pause, auto-continue and day start settings', (tester) async {
    final app = await launch(tester);
    await openSettings(tester);
    expect(find.text('2 lần'), findsOneWidget);
    expect(find.text('5 phút'), findsOneWidget);

    await tester.tap(find.text('Tạm dừng khi bị gián đoạn'));
    await settle(tester);
    await tester.tap(find.text('3 lần').last);
    await settle(tester);
    expect(app.settings.value.maxPauses, 3);
    expect(app.timer.rules.maxPauses, 3);

    await tester.tap(find.text('Mỗi lần tối đa'));
    await settle(tester);
    await tester.tap(find.text('10 phút').last);
    await settle(tester);
    expect(app.timer.rules.pauseMinutes, 10);

    await reveal(tester, find.text('Tự chạy tiếp'));
    await tester.tap(find.text('Tự chạy tiếp'));
    await settle(tester);
    expect(app.timer.rules.autoContinue, isTrue);

    // Pausing off: the length has nothing to set.
    await tester.tap(find.text('Tạm dừng khi bị gián đoạn'));
    await settle(tester);
    await tester.tap(find.text('Tắt').last);
    await settle(tester);
    expect(app.settings.value.maxPauses, 0);
    await tester.tap(find.text('Mỗi lần tối đa'));
    await settle(tester);
    expect(find.text('15 phút'), findsNothing, reason: 'no menu');

    await reveal(tester, find.text('Ngày mới bắt đầu lúc'));
    expect(find.text('0:00'), findsOneWidget);
    await tester.tap(find.text('Ngày mới bắt đầu lúc'));
    await settle(tester);
    await tester.tap(find.text('4:00').last);
    await settle(tester);
    expect(app.settings.value.dayStartHour, 4);

    await close(tester);
    final again = await launch(tester);
    final s = again.settings.value;
    expect(
      (s.maxPauses, s.pauseMinutes, s.autoContinue, s.dayStartHour),
      (0, 10, true, 4),
    );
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
        maxPauses: 3,
        pauseMinutes: 10,
        autoContinue: true,
        dayStartHour: 4,
        uiScale: 130,
      );
      expect(AppSettings.fromJson(s.toJson()), s);
      expect(
        s.timerRules,
        const TimerRules(maxPauses: 3, pauseMinutes: 10, autoContinue: true),
      );
    });

    test('anything unknown falls back to the defaults', () {
      expect(AppSettings.fromJson(null), const AppSettings());
      expect(
        AppSettings.fromJson({
          'theme': 'neon',
          'sound': 'yes',
          'firstWeekday': 3,
          'maxPauses': 7,
          'pauseMinutes': -1,
          'autoContinue': 'on',
          'dayStartHour': 12,
          'uiScale': 175,
        }),
        const AppSettings(),
      );
    });
  });
}
