import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pomo/app.dart';
import 'package:pomo/app_services.dart';
import 'package:pomo/core/formats.dart';
import 'package:pomo/domain/timer_engine.dart';
import 'package:pomo/features/notion/notion_screen.dart';
import 'package:pomo/features/settings/settings_screen.dart';
import 'package:pomo/widgets/round_icon_button.dart';

import '../support/fake_schedule.dart';
import '../support/test_app.dart';

/// Scrolls [finder] to the middle of the screen (clear of the edges).
Future<void> centre(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pump();
}

Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

// A made-up schedule; nothing here is anyone's real plan.
void main() {
  late TestDevice device;
  late FakeSchedule schedule;
  AppServices? services;

  setUp(() {
    device = TestDevice();
    schedule = FakeSchedule(device.notion);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    schedule
      ..add(
        'W1 · Practice',
        today,
        types: ['🔤 Vocabulary', '🎧 Listening'],
        todos: [
          'Block 1 · Vocabulary (20 min): new cards',
          'Block 2 · Listening (10 min)',
          'Block 3 · Grammar drill (25 min)',
        ],
      )
      ..add(
        'Finish the deck',
        today,
        end: today.add(const Duration(days: 20)),
        status: 'In progress',
      )
      ..add(
        'W2 · Next week',
        today.add(const Duration(days: 7)),
        types: ['🎧 Listening'],
        todos: ['Block 1 · Listening (30 min)'],
      );
  });

  Future<AppServices> launch(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 860) * 3;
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

  Future<void> connect(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Cài đặt'));
    await settle(tester);
    final row = find.text('Notion Schedule');
    await tester.scrollUntilVisible(
      row,
      150,
      scrollable: find
          .descendant(
            of: find.byType(SettingsScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await Scrollable.ensureVisible(tester.element(row), alignment: 0.5);
    await tester.pump();
    expect(find.text('Chưa kết nối · chạm để cài'), findsOneWidget);
    await tester.tap(row);
    await settle(tester);
    expect(find.byType(NotionScreen), findsOneWidget);

    // A wrong-looking token is caught before anything is sent.
    await tester.enterText(find.byType(TextField), 'hello there');
    await centre(tester, find.text('Kiểm tra'));
    await tester.tap(find.text('Kiểm tra'));
    await settle(tester);
    expect(find.textContaining('Chưa giống API token'), findsOneWidget);
    expect(device.notion.sent, isEmpty);

    await tester.enterText(find.byType(TextField), FakeSchedule.token);
    await centre(tester, find.text('Kiểm tra'));
    await tester.tap(find.text('Kiểm tra'));
    await settle(tester);
    expect(find.text('Cấu trúc đúng'), findsOneWidget);
    expect(find.text('Quyền vừa đủ'), findsOneWidget);
    expect(find.text('Chưa thấy Focus Log'), findsOneWidget);
    await centre(tester, find.text('Kết nối'));
    await tester.tap(find.text('Kết nối'));
    await settle(tester);
    expect(find.text('Đang kết nối'), findsOneWidget);
    expect(find.text('Ghi tiến độ vào Notion'), findsOneWidget);
    expect(device.notionTokens.token, FakeSchedule.token);

    await tester.pageBack();
    await settle(tester);
  }

  testWidgets('connect in Settings, then run today from the timer', (
    tester,
  ) async {
    final app = await launch(tester);
    expect(find.byTooltip('Hôm nay (Notion)'), findsNothing);
    await connect(tester);
    expect(find.textContaining('Đã kết nối'), findsOneWidget);
    expect(find.text('Chỉ kết nối api.notion.com'), findsOneWidget);
    await tester.tap(find.byTooltip('Về đồng hồ'));
    await settle(tester);

    await tester.tap(find.byTooltip('Hôm nay (Notion)'));
    await settle(tester);
    expect(find.text('W1 · Practice'), findsOneWidget);
    expect(find.text('Finish the deck'), findsOneWidget);
    expect(find.text('Vocabulary'), findsWidgets);
    expect(find.text('Chọn tag'), findsOneWidget, reason: 'Grammar drill');
    expect(find.text('1×20m'), findsOneWidget);

    // The block without a tag asks first, then everything runs.
    await tester.tap(find.text('Bắt đầu cả buổi'));
    await settle(tester);
    expect(find.text('“Grammar drill” thuộc tag nào?'), findsOneWidget);
    await tester.tap(find.text('Học tập').last);
    await settle(tester);

    expect(app.timer.state.phase, TimerPhase.focus);
    expect(app.timer.run?.blocks, hasLength(3));
    expect(app.timer.task.name, 'Vocabulary');
    expect(find.text('Vocabulary · block 1/3 · cycle 1/3'), findsOneWidget);
    await close(tester);
  });

  testWidgets('one block can run on its own; a session can be left', (
    tester,
  ) async {
    final app = await launch(tester);
    await connect(tester);
    await tester.tap(find.byTooltip('Về đồng hồ'));
    await settle(tester);
    await tester.tap(find.byTooltip('Hôm nay (Notion)'));
    await settle(tester);

    await tester.tap(find.text('Listening').first);
    await settle(tester);
    expect(app.timer.state.phase, TimerPhase.focus);
    expect(app.timer.remaining.inSeconds, closeTo(600, 2));

    app.timer.stopFocus();
    await settle(tester);
    expect(find.text('Rời buổi này'), findsOneWidget);
    await tester.tap(find.text('Rời buổi này'));
    await settle(tester);
    expect(app.timer.run, isNull);
    await close(tester);
  });

  testWidgets('the calendar shows the plan of each day, the days ahead too', (
    tester,
  ) async {
    await launch(tester);
    await connect(tester);
    await tester.tap(find.byTooltip('Về đồng hồ'));
    await settle(tester);
    await tester.tap(find.byTooltip('Lịch'));
    await settle(tester);

    // Today's session above the timeline: its blocks and what is left.
    final today = find.bySemanticsLabel(RegExp(r'^W1 · Practice, 0 trên 3'));
    expect(today, findsOneWidget);
    expect(find.text('còn 55 phút'), findsOneWidget);
    await tester.tap(today);
    await settle(tester);
    expect(find.text('Hôm nay'), findsOneWidget);
    expect(find.text('Bắt đầu cả buổi'), findsOneWidget);
    await tester.tapAt(const Offset(200, 20));
    await settle(tester);

    // A week ahead: the plan, and nothing to add yet.
    await tester.tap(find.byTooltip('Tuần sau'));
    await settle(tester);
    final add = tester.widget<RoundIconButton>(
      find.ancestor(
        of: find.byTooltip('Thêm phiên'),
        matching: find.byType(RoundIconButton),
      ),
    );
    expect(add.onPressed, isNull);
    expect(find.text('Chưa có phiên nào trong ngày này'), findsNothing);
    final next = find.bySemanticsLabel(RegExp(r'^W2 · Next week'));
    expect(next, findsOneWidget);
    await tester.tap(next);
    await settle(tester);
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day + 7);
    expect(find.text('${weekdayLong(day)} ${dayMonth(day)}'), findsWidgets);
    expect(find.textContaining('còn 7 ngày'), findsOneWidget);
    expect(find.text('Listening'), findsWidgets);
    expect(find.text('Bắt đầu cả buổi'), findsOneWidget);
    await close(tester);
  });
}
