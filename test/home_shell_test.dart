import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pomo/app.dart';
import 'package:pomo/app_services.dart';
import 'package:pomo/core/clock.dart';
import 'package:pomo/domain/focus_session.dart';
import 'package:pomo/features/calendar/calendar_screen.dart';
import 'package:pomo/features/calendar/session_sheet.dart';
import 'package:pomo/features/settings/settings_screen.dart';
import 'package:pomo/features/summary/summary_screen.dart';

import 'support/test_app.dart';

Future<void> frames(WidgetTester tester, [int ms = 700]) async {
  await tester.pump();
  for (var t = 0; t < ms; t += 50) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  late TestDevice device;
  AppServices? services;
  // Friday, 4 December 2026, 10:02.
  final now = DateTime(2026, 12, 4, 10, 2);

  setUp(() => device = TestDevice());

  Future<AppServices> launch(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 780) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final opened = services = await device.open(clock: FakeClock(now));
    await tester.pumpWidget(PomoApp(services: opened));
    await frames(tester, 400);
    return opened;
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    services?.dispose();
    services = null;
  }

  void addSession(AppServices app, DateTime start, int minutes) {
    final task = app.tasks.first;
    app.sessions.add(
      FocusSession(
        id: '$start',
        taskId: task.id,
        taskName: task.name,
        taskColor: task.colorValue,
        start: start.toUtc(),
        end: start.add(Duration(minutes: minutes)).toUtc(),
        plannedSeconds: minutes * 60,
        focusedSeconds: minutes * 60,
        result: SessionResult.completed,
        cycle: 1,
        totalCycles: 4,
        device: 'test',
      ),
    );
    app.timer.sessionsVersion.value++;
  }

  /// Android's back gesture.
  Future<void> back(WidgetTester tester) async {
    final dynamic app = tester.state(find.byType(WidgetsApp));
    await app.didPopRoute();
    await frames(tester);
  }

  Finder summary() => find.byType(SummaryScreen);

  testWidgets('the chart button opens the summary; the arrow closes it', (
    tester,
  ) async {
    await launch(tester);
    await tester.tap(find.byTooltip('Thống kê'));
    await frames(tester);
    expect(summary(), findsOneWidget);
    expect(find.text('Tuần 49 · 30/11 – 6/12'), findsOneWidget);

    await tester.tap(find.byTooltip('Đóng thống kê'));
    await frames(tester);
    expect(summary(), findsNothing);
    await close(tester);
  });

  testWidgets('swipe up opens the summary, swipe down closes it', (
    tester,
  ) async {
    await launch(tester);
    await tester.fling(find.text('25:00'), const Offset(0, -300), 1500);
    await frames(tester);
    expect(summary(), findsOneWidget);

    // Down on the header…
    await tester.fling(find.text('Thống kê').last, const Offset(0, 300), 1500);
    await frames(tester);
    expect(summary(), findsNothing);

    // …or a pull down at the top of the list.
    await tester.fling(find.text('25:00'), const Offset(0, -300), 1500);
    await frames(tester);
    await tester.fling(find.text('Tập trung'), const Offset(0, 300), 1500);
    await frames(tester);
    expect(summary(), findsNothing);
    await close(tester);
  });

  testWidgets('a small pull springs back open', (tester) async {
    await launch(tester);
    await tester.tap(find.byTooltip('Thống kê'));
    await frames(tester);
    await tester.drag(find.text('Thống kê').last, const Offset(0, 60));
    await frames(tester);
    expect(summary(), findsOneWidget);
    expect(find.text('Tập trung'), findsOneWidget);
    await close(tester);
  });

  testWidgets('the summary adds up the period and compares it', (tester) async {
    final app = await launch(tester);
    addSession(app, DateTime(2026, 12, 3, 9), 25); // yesterday
    addSession(app, DateTime(2026, 12, 4, 8), 25);
    addSession(app, DateTime(2026, 12, 4, 9), 25);
    await tester.tap(find.byTooltip('Thống kê'));
    await frames(tester);
    expect(find.text('1 giờ 15 phút'), findsOneWidget); // the week

    await tester.tap(find.text('Ngày'));
    await frames(tester);
    expect(find.text('Hôm nay, 4/12'), findsOneWidget);
    expect(find.text('50 phút'), findsOneWidget);
    // Twice yesterday's focus by this time of day.
    expect(find.textContaining('100% so với hôm qua'), findsOneWidget);

    await tester.tap(find.byTooltip('Trước'));
    await frames(tester);
    expect(find.text('Hôm qua, 3/12'), findsOneWidget);
    expect(find.text('25 phút'), findsOneWidget);
    await close(tester);
  });

  testWidgets('"+" on the summary adds a session', (tester) async {
    await launch(tester);
    await tester.tap(find.byTooltip('Thống kê'));
    await frames(tester);
    await tester.tap(find.byTooltip('Thêm phiên'));
    await frames(tester);
    expect(find.byType(SessionSheet), findsOneWidget);
    await close(tester);
  });

  testWidgets('back goes home from every side screen', (tester) async {
    await launch(tester);
    await tester.tap(find.byTooltip('Thống kê'));
    await frames(tester);
    await back(tester);
    expect(summary(), findsNothing);

    await tester.tap(find.byTooltip('Lịch'));
    await frames(tester);
    expect(find.byType(CalendarScreen), findsOneWidget);
    await back(tester);
    expect(find.byType(CalendarScreen), findsNothing);

    await tester.tap(find.byTooltip('Cài đặt'));
    await frames(tester);
    expect(find.byType(SettingsScreen), findsOneWidget);
    await back(tester);
    expect(find.byType(SettingsScreen), findsNothing);
    expect(find.text('25:00'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a running focus keeps the screen to itself', (tester) async {
    await launch(tester);
    await tester.tap(find.text('Bắt đầu'));
    await frames(tester);
    await tester.fling(find.text('25:00'), const Offset(-300, 0), 1500);
    await frames(tester);
    expect(find.byType(CalendarScreen), findsNothing);
    await tester.fling(find.text('25:00'), const Offset(0, -300), 1500);
    await frames(tester);
    expect(summary(), findsNothing);
    expect(find.text('Giữ 10 giây để dừng'), findsOneWidget);
    await close(tester);
  });
}
