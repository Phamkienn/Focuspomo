import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pomo/app.dart';
import 'package:pomo/app_services.dart';
import 'package:pomo/core/clock.dart';
import 'package:pomo/domain/focus_session.dart';
import 'package:pomo/features/calendar/calendar_screen.dart';
import 'package:pomo/features/calendar/session_sheet.dart';

import 'support/test_app.dart';

/// Frame by frame, so sheets and pages really move.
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

  Future<AppServices> launch(
    WidgetTester tester, {
    Size size = const Size(360, 780),
  }) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final opened = services = await device.open(clock: FakeClock(now));
    await tester.pumpWidget(PomoApp(services: opened));
    await frames(tester, 400);
    return opened;
  }

  Future<void> openCalendar(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Lịch'));
    await frames(tester);
    expect(find.byType(CalendarScreen), findsOneWidget);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    services?.dispose();
    services = null;
  }

  void addSession(AppServices app, String id, DateTime start, int minutes) {
    final task = app.tasks.first;
    app.sessions.add(
      FocusSession(
        id: id,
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

  List<FocusSession> today(AppServices app) => app.sessions.between(
    DateTime(2026, 12, 4).toUtc(),
    DateTime(2026, 12, 5).toUtc(),
  );

  testWidgets('a swipe left from the timer opens today; back returns', (
    tester,
  ) async {
    await launch(tester);
    await tester.fling(find.text('25:00'), const Offset(-300, 0), 1500);
    await frames(tester);
    expect(find.text('Tuần 49 · 30/11 – 6/12'), findsOneWidget);
    expect(find.text('Chưa có phiên nào trong ngày này'), findsOneWidget);

    await tester.tap(find.byTooltip('Về đồng hồ'));
    await frames(tester);
    expect(find.byType(CalendarScreen), findsNothing);
    await close(tester);
  });

  testWidgets('sessions show as blocks; tap one to edit it', (tester) async {
    final app = await launch(tester);
    addSession(app, 'a', DateTime(2026, 12, 4, 8, 30), 25);
    await openCalendar(tester);
    expect(
      find.bySemanticsLabel('Học tập, 08:30 đến 08:55, 25 phút'),
      findsOneWidget,
    );

    await tester.tap(find.bySemanticsLabel(RegExp('^Học tập, 08:30')));
    await frames(tester);
    expect(find.text('Sửa phiên'), findsOneWidget);
    await tester.tap(find.text('Đọc')); // the other task
    await tester.tap(find.byTooltip('Thêm 5 phút'));
    await tester.pump();
    expect(find.text('30 phút'), findsOneWidget);
    await tester.tap(find.text('Lưu'));
    await frames(tester);

    final edited = today(app).single;
    expect(edited.taskName, 'Đọc');
    expect(edited.focusedSeconds, 30 * 60);
    expect(edited.end.toLocal(), DateTime(2026, 12, 4, 9));
    expect(
      find.bySemanticsLabel('Đọc, 08:30 đến 09:00, 30 phút'),
      findsOneWidget,
    );
    await close(tester);
  });

  testWidgets('a paused session says so', (tester) async {
    final app = await launch(tester);
    addSession(app, 'p', DateTime(2026, 12, 4, 8, 30), 25);
    final saved = app.sessions.byId('p')!;
    app.sessions
      ..delete('p')
      ..add(
        FocusSession(
          id: 'q',
          taskId: saved.taskId,
          taskName: saved.taskName,
          taskColor: saved.taskColor,
          start: saved.start,
          end: saved.end.add(const Duration(minutes: 3)),
          plannedSeconds: saved.plannedSeconds,
          focusedSeconds: saved.focusedSeconds,
          result: SessionResult.completed,
          cycle: 1,
          totalCycles: 4,
          device: 'test',
          pauses: 1,
          pausedSeconds: 180,
        ),
      );
    app.timer.sessionsVersion.value++;
    await openCalendar(tester);
    expect(
      find.bySemanticsLabel(
        'Học tập, 08:30 đến 08:58, 25 phút, tạm dừng 1 lần',
      ),
      findsOneWidget,
    );
    await tester.tap(find.bySemanticsLabel(RegExp('^Học tập, 08:30')));
    await frames(tester);
    expect(find.text('Tạm dừng 1 lần · 3 phút'), findsOneWidget);
    await close(tester);
  });

  testWidgets('back-to-back sessions make one block; pick one to edit', (
    tester,
  ) async {
    final app = await launch(tester);
    addSession(app, 'a', DateTime(2026, 12, 4, 8, 0), 25);
    addSession(app, 'b', DateTime(2026, 12, 4, 8, 30), 25);
    addSession(app, 'c', DateTime(2026, 12, 4, 9, 0), 25);
    await openCalendar(tester);
    expect(
      find.bySemanticsLabel(
        'Học tập, 08:00 đến 09:25, 3 phiên, tập trung 1 giờ 15 phút',
      ),
      findsOneWidget,
    );

    await tester.tap(find.bySemanticsLabel(RegExp('^Học tập, 08:00')));
    await frames(tester);
    expect(find.text('Chọn một phiên để sửa hoặc xoá'), findsOneWidget);
    expect(find.text('08:30 – 08:55'), findsOneWidget);
    await tester.tap(find.text('08:30 – 08:55'));
    await frames(tester);
    expect(find.text('Sửa phiên'), findsOneWidget);
    await tester.tap(find.text('Dừng sớm'));
    await tester.tap(find.text('Lưu'));
    await frames(tester);
    final b = today(app).firstWhere((s) => s.id == 'b');
    expect(b.result, SessionResult.stopped);
    expect(
      find.bySemanticsLabel(RegExp(r'^Học tập, 08:00 .*1 phiên dừng sớm$')),
      findsOneWidget,
    );
    await close(tester);
  });

  testWidgets('saving without changes keeps the recorded times', (
    tester,
  ) async {
    final app = await launch(tester);
    final start = DateTime(2026, 12, 4, 8, 30, 17);
    addSession(app, 'a', start, 25);
    await openCalendar(tester);
    await tester.tap(find.bySemanticsLabel(RegExp('^Học tập, 08:30')));
    await frames(tester);
    await tester.tap(find.text('Dừng sớm'));
    await tester.tap(find.text('Lưu'));
    await frames(tester);
    final s = today(app).single;
    expect(s.start, start.toUtc());
    expect(s.result, SessionResult.stopped);
    await close(tester);
  });

  testWidgets('"+" adds a session that just ended', (tester) async {
    final app = await launch(tester);
    await openCalendar(tester);
    await tester.tap(find.byTooltip('Thêm phiên'));
    await frames(tester);
    expect(find.byType(SessionSheet), findsOneWidget);
    // 25 minutes of the current task, ending at the last 5-minute mark.
    expect(find.text('09:35'), findsOneWidget);
    expect(find.text('10:00'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Thêm phiên'));
    await frames(tester);
    final added = today(app).single;
    expect(added.taskName, 'Học tập');
    expect(added.start.toLocal(), DateTime(2026, 12, 4, 9, 35));
    expect(added.focusedSeconds, 25 * 60);
    expect(added.device, 'test');
    expect(find.bySemanticsLabel(RegExp('^Học tập, 09:35')), findsOneWidget);
    await close(tester);
  });

  testWidgets('a session cannot end in the future', (tester) async {
    final app = await launch(tester);
    await openCalendar(tester);
    await tester.tap(find.byTooltip('Thêm phiên'));
    await frames(tester);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byTooltip('Thêm 5 phút'));
      await tester.pump();
    }
    expect(find.textContaining('kết thúc ở tương lai'), findsOneWidget);
    final save = find.widgetWithText(FilledButton, 'Thêm phiên');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    // Starting earlier fixes it.
    await tester.tap(find.byTooltip('Ngày trước'));
    await tester.pump();
    expect(find.text('Hôm qua'), findsOneWidget);
    await tester.tap(save);
    await frames(tester);
    expect(today(app), isEmpty);
    expect(
      app.sessions.between(
        DateTime(2026, 12, 3).toUtc(),
        DateTime(2026, 12, 4).toUtc(),
      ),
      hasLength(1),
    );
    await close(tester);
  });

  testWidgets('delete asks first, then the session is gone', (tester) async {
    final app = await launch(tester);
    addSession(app, 'a', DateTime(2026, 12, 4, 8, 30), 25);
    await openCalendar(tester);
    await tester.tap(find.bySemanticsLabel(RegExp('^Học tập, 08:30')));
    await frames(tester);
    await tester.tap(find.text('Xoá'));
    await frames(tester, 300);
    expect(find.text('Xoá phiên này?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Xoá').last);
    await frames(tester);
    expect(today(app), isEmpty);
    expect(find.text('Chưa có phiên nào trong ngày này'), findsOneWidget);
    await close(tester);
  });

  testWidgets('with the day starting at 4:00, 2 a.m. is still yesterday', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    // Saturday 5 December, 2:00 at night.
    final app = services = await device.open(
      clock: FakeClock(DateTime(2026, 12, 5, 2)),
    );
    app.settings.update((s) => s.copyWith(dayStartHour: 4));
    addSession(app, 'evening', DateTime(2026, 12, 4, 21), 25);
    addSession(app, 'night', DateTime(2026, 12, 5, 1, 10), 25);
    addSession(app, 'monday', DateTime(2026, 11, 30, 9), 25);
    await tester.pumpWidget(PomoApp(services: app));
    await frames(tester, 400);
    // The pile: the week (from Monday 4:00) has all three.
    expect(find.bySemanticsLabel('Tuần này: 3 cà chua'), findsOneWidget);

    await openCalendar(tester);
    // Friday's column runs 4:00 to 4:00: the evening and the night.
    expect(find.bySemanticsLabel('Thứ Sáu 4/12, hôm nay'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Học tập, 21:00 đến 21:25, 25 phút'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Học tập, 01:10 đến 01:35, 25 phút'),
      findsOneWidget,
    );
    // The night sits below the evening, at the end of the day.
    expect(
      tester.getTopLeft(find.bySemanticsLabel(RegExp('^Học tập, 01:10'))).dy,
      greaterThan(
        tester.getTopLeft(find.bySemanticsLabel(RegExp('^Học tập, 21:00'))).dy,
      ),
    );
    await close(tester);

    // Back to midnight: Saturday has only the night.
    final again = services = await device.open(
      clock: FakeClock(DateTime(2026, 12, 5, 2)),
    );
    again.settings.update((s) => s.copyWith(dayStartHour: 0));
    await tester.pumpWidget(PomoApp(services: again));
    await frames(tester, 400);
    await openCalendar(tester);
    expect(
      find.bySemanticsLabel('Học tập, 01:10 đến 01:35, 25 phút'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel(RegExp('^Học tập, 21:00')), findsNothing);
    await close(tester);
  });

  testWidgets('weeks step back, never past this week', (tester) async {
    await launch(tester);
    await openCalendar(tester);
    final forward = find.byTooltip('Tuần sau');
    expect(
      tester
          .widget<IconButton>(
            find.ancestor(of: forward, matching: find.byType(IconButton)),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.byTooltip('Tuần trước'));
    await frames(tester, 300);
    expect(find.text('Tuần 48 · 23/11 – 29/11'), findsOneWidget);
    expect(find.text('Hôm nay'), findsOneWidget);
    await tester.tap(find.text('Hôm nay'));
    await frames(tester, 300);
    expect(find.text('Tuần 49 · 30/11 – 6/12'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a wide screen opens on the week; a day opens on its own', (
    tester,
  ) async {
    final app = await launch(tester, size: const Size(1180, 820));
    addSession(app, 'a', DateTime(2026, 12, 2, 9), 25);
    await openCalendar(tester);
    expect(find.bySemanticsLabel(RegExp('^Học tập, 09:00')), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Thứ Năm 3/12'));
    await frames(tester, 400);
    expect(find.text('Chưa có phiên nào trong ngày này'), findsOneWidget);
    await close(tester);
  });
}
