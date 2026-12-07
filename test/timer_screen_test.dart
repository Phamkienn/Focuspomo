import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart'
    show FilledButton, LinearProgressIndicator;
import 'package:flutter_test/flutter_test.dart';
import 'package:pomo/app.dart';
import 'package:pomo/app_services.dart';
import 'package:pomo/domain/block_list.dart';
import 'package:pomo/domain/timer_engine.dart';
import 'package:pomo/features/tasks/task_editor_screen.dart';
import 'package:pomo/features/timer/cycle_dots.dart';
import 'package:pomo/features/timer/duration_ruler.dart';
import 'package:pomo/features/timer/rolling_clock.dart';
import 'package:pomo/features/timer/tomato_mascot.dart';
import 'package:pomo/services/app_blocker.dart';
import 'package:pomo/services/timer_alerts.dart';

import 'support/test_app.dart';

/// One frame to start transitions, then time for them to finish.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  late TestDevice device;
  AppServices? services;

  setUp(() => device = TestDevice());

  Future<AppServices> launch(
    WidgetTester tester, {
    Size size = const Size(360, 780),
    double dpr = 3,
  }) async {
    tester.view.physicalSize = size * dpr;
    tester.view.devicePixelRatio = dpr;
    addTearDown(tester.view.reset);
    final opened = services = await device.open();
    await tester.pumpWidget(PomoApp(services: opened));
    await settle(tester);
    return opened;
  }

  /// Closes the app like the OS would: no timers may be left behind.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    services?.dispose();
    services = null;
  }

  Future<void> holdToStop(WidgetTester tester) async {
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Giữ 10 giây để dừng')),
    );
    await tester.pump(); // the hold animation starts on this frame
    await tester.pump(const Duration(milliseconds: 10100));
    await gesture.up();
    await settle(tester);
  }

  testWidgets('idle: the first task, its cycles and an empty pile', (
    tester,
  ) async {
    await launch(tester);
    expect(find.text('25:00'), findsOneWidget);
    expect(find.text('Học tập'), findsOneWidget);
    expect(find.text('Cycle 1/4'), findsOneWidget);
    expect(find.text('Bắt đầu'), findsOneWidget);
    expect(find.bySemanticsLabel('Tuần này chưa có cà chua'), findsOneWidget);
    expect(find.byType(TomatoMascot), findsNothing, reason: 'no big tomato');
    await close(tester);
  });

  testWidgets('a full cycle: focus, good job, break, then cycle 2', (
    tester,
  ) async {
    final app = await launch(tester);

    await tester.tap(find.text('Bắt đầu'));
    await settle(tester);
    expect(find.text('25:00'), findsOneWidget);
    expect(find.text('Giữ 10 giây để dừng'), findsOneWidget);
    expect(find.text('Học tập · cycle 1/4'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    expect(find.text('24:59'), findsOneWidget);

    await tester.pump(const Duration(minutes: 25));
    await settle(tester);
    expect(find.text('Làm tốt lắm!'), findsOneWidget);
    expect(find.text('Xong cycle 1/4 · Học tập'), findsOneWidget);
    expect(device.alerts.rings, 1);

    await tester.tap(find.text('Nghỉ ngắn 5 phút'));
    await settle(tester);
    expect(find.text('Nghỉ ngắn'), findsOneWidget);
    expect(find.text('05:00'), findsOneWidget);
    expect(find.text('Dừng nghỉ'), findsOneWidget);

    await tester.pump(const Duration(minutes: 5));
    await settle(tester);
    expect(app.timer.state.phase, TimerPhase.idle);
    expect(find.text('Hết giờ nghỉ · sẵn sàng chưa?'), findsOneWidget);
    expect(find.text('Cycle 2/4'), findsOneWidget);
    expect(find.bySemanticsLabel('Tuần này: 1 cà chua'), findsOneWidget);
    expect(device.alerts.rings, 2);
    await close(tester);
  });

  testWidgets('hold to stop after 2 minutes keeps a stopped session', (
    tester,
  ) async {
    final app = await launch(tester);
    await tester.tap(find.text('Bắt đầu'));
    await settle(tester);
    await tester.pump(const Duration(minutes: 2));

    await holdToStop(tester);
    expect(app.timer.state.phase, TimerPhase.idle);
    expect(
      find.bySemanticsLabel('Tuần này: 1 cà chua, 1 quả dừng sớm'),
      findsOneWidget,
    );
    await close(tester);
  });

  group('pause', () {
    Finder pill(String label) => find.widgetWithText(FilledButton, label);

    testWidgets('pause holds the countdown; resume goes on', (tester) async {
      final app = await launch(tester);
      await tester.tap(find.text('Bắt đầu'));
      await settle(tester);
      await tester.pump(const Duration(minutes: 1));
      expect(find.text('còn 2 lần · tối đa 5 phút'), findsOneWidget);

      await tester.tap(pill('Tạm dừng'));
      await settle(tester);
      expect(app.timer.state.isPaused, isTrue);
      expect(pill('Tạm dừng'), findsNothing);
      expect(pill('Tiếp tục'), findsOneWidget);
      final shown = find.text('24:00');
      expect(shown, findsOneWidget);

      await tester.pump(const Duration(seconds: 30));
      expect(find.text('24:00'), findsOneWidget, reason: 'stands still');
      expect(find.text('Tự chạy tiếp sau 04:30'), findsOneWidget);

      await tester.tap(pill('Tiếp tục'));
      await settle(tester);
      expect(app.timer.state.isPaused, isFalse);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('23:59'), findsOneWidget);
      expect(find.text('còn 1 lần · tối đa 5 phút'), findsOneWidget);

      // The second and last pause.
      await tester.tap(pill('Tạm dừng'));
      await settle(tester);
      await tester.tap(pill('Tiếp tục'));
      await settle(tester);
      expect(pill('Tạm dừng'), findsNothing);
      expect(find.text('Đã hết lượt tạm dừng'), findsOneWidget);
      await close(tester);
    });

    testWidgets('a pause that runs out rings and goes on', (tester) async {
      final app = await launch(tester);
      await tester.tap(find.text('Bắt đầu'));
      await settle(tester);
      await tester.tap(pill('Tạm dừng'));
      await settle(tester);
      expect(device.alerts.pause, isNotNull);

      await tester.pump(const Duration(minutes: 5));
      await settle(tester);
      expect(app.timer.state.isPaused, isFalse);
      expect(device.alerts.rings, 1);
      expect(device.alerts.pause, isNull);
      expect(pill('Tạm dừng'), findsOneWidget, reason: 'one pause left');
      await close(tester);
    });

    testWidgets('hold to stop works while paused', (tester) async {
      final app = await launch(tester);
      await tester.tap(find.text('Bắt đầu'));
      await settle(tester);
      await tester.pump(const Duration(minutes: 3));
      await tester.tap(pill('Tạm dừng'));
      await settle(tester);
      await holdToStop(tester);
      expect(app.timer.state.phase, TimerPhase.idle);
      final session = app.sessions
          .between(DateTime.utc(2000), DateTime.utc(2100))
          .single;
      expect(session.pauses, 1);
      await close(tester);
    });

    testWidgets('no pause button in exam mode', (tester) async {
      final app = await launch(tester);
      app.tasks.save(app.timer.task.copyWith(examMode: true));
      await settle(tester);
      await tester.tap(find.text('Bắt đầu'));
      await settle(tester);
      expect(pill('Tạm dừng'), findsNothing);
      expect(find.textContaining('tạm dừng'), findsNothing);
      await close(tester);
    });
  });

  testWidgets('letting go early does not stop', (tester) async {
    final app = await launch(tester);
    await tester.tap(find.text('Bắt đầu'));
    await settle(tester);

    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Giữ 10 giây để dừng')),
    );
    await tester.pump();
    // Even 9 seconds is not enough.
    await tester.pump(const Duration(seconds: 9));
    await gesture.up();
    await settle(tester);
    expect(app.timer.state.phase, TimerPhase.focus);
    await close(tester);
  });

  testWidgets('stopping in the first minute saves nothing', (tester) async {
    await launch(tester);
    await tester.tap(find.text('Bắt đầu'));
    await settle(tester);
    await tester.pump(const Duration(seconds: 30));

    await holdToStop(tester);
    expect(find.text('Chưa đủ 1 phút nên không lưu'), findsOneWidget);
    expect(find.bySemanticsLabel('Tuần này chưa có cà chua'), findsOneWidget);
    await close(tester);
  });

  testWidgets('+5 phút adds time to the same session', (tester) async {
    final app = await launch(tester);
    await tester.tap(find.text('Bắt đầu'));
    await settle(tester);
    await tester.pump(const Duration(minutes: 25));
    await settle(tester);

    await tester.tap(find.text('+5 phút'));
    await settle(tester);
    expect(find.text('Học tập · cycle 1/4 · thêm giờ'), findsOneWidget);
    expect(find.text('05:00'), findsOneWidget);

    await tester.pump(const Duration(minutes: 5));
    await settle(tester);
    expect(find.text('Làm tốt lắm!'), findsOneWidget);

    await tester.tap(find.text('Bỏ qua nghỉ'));
    await settle(tester);
    expect(app.timer.state.cycle, 2, reason: 'skipping starts cycle 2');
    expect(app.timer.state.phase, TimerPhase.focus);
    await holdToStop(tester);
    final saved = app.sessions.between(DateTime.utc(2000), DateTime.utc(3000));
    expect(saved.map((s) => s.focusedSeconds), [30 * 60]);
    expect(find.bySemanticsLabel('Tuần này: 1 cà chua'), findsOneWidget);
    await close(tester);
  });

  testWidgets('notifications follow the timer', (tester) async {
    final app = await launch(tester);
    await tester.tap(find.text('Bắt đầu'));
    await settle(tester);

    final alerts = device.alerts;
    expect(alerts.calls, containsAllInOrder(['schedule', 'permission']));
    expect(
      alerts.end,
      app.timer.state.segmentStart!.add(const Duration(minutes: 25)),
    );
    expect(alerts.runningTitle, 'Đang tập trung');
    expect(alerts.doneTitle, 'Hết giờ tập trung');
    expect(alerts.doneBody, 'Xong cycle 1/4. Nghỉ ngắn nhé.');

    await tester.pump(const Duration(minutes: 3));
    await holdToStop(tester);
    expect(alerts.calls.last, 'cancel');
    expect(
      alerts.calls.where((c) => c == 'permission'),
      hasLength(1),
      reason: 'asked once',
    );
    await close(tester);
  });

  testWidgets('a running timer survives closing the app', (tester) async {
    var app = await launch(tester);
    await tester.tap(find.text('Bắt đầu'));
    await settle(tester);
    await tester.pump(const Duration(minutes: 1));
    await close(tester);

    app = await launch(tester);
    expect(app.timer.state.phase, TimerPhase.focus);
    expect(find.text('24:00'), findsOneWidget);

    await tester.pump(const Duration(minutes: 24));
    await settle(tester);
    expect(find.text('Làm tốt lắm!'), findsOneWidget);
    await close(tester);
  });

  testWidgets('tap the digits: a ruler sets the focus length', (tester) async {
    final app = await launch(tester);
    await tester.tap(find.text('25:00'));
    await settle(tester);
    expect(find.text('Xong'), findsOneWidget);
    expect(find.text('phút tập trung · Học tập'), findsOneWidget);

    // Five minutes to the left (after the touch slop): 30.
    final ruler = find.byType(DurationRuler);
    const slop = 20.0;
    await tester.drag(
      ruler,
      const Offset(-5 * DurationRuler.spacing - slop, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('30:00'), findsOneWidget);
    expect(app.timer.task.focusMinutes, 25, reason: 'kept only on "Xong"');

    await tester.tap(find.text('Xong'));
    await settle(tester);
    expect(find.text('Xong'), findsNothing);
    expect(find.text('30:00'), findsOneWidget);
    expect(app.timer.task.focusMinutes, 30);
    expect(app.tasks.first.focusMinutes, 30);

    // Back closes the ruler too, keeping the choice.
    await tester.tap(find.text('30:00'));
    await settle(tester);
    await tester.drag(ruler, const Offset(3 * DurationRuler.spacing + slop, 0));
    await tester.pumpAndSettle();
    final dynamic shell = tester.state(find.byType(WidgetsApp));
    await shell.didPopRoute();
    await settle(tester);
    expect(find.text('Xong'), findsNothing);
    expect(app.timer.task.focusMinutes, 27);
    await close(tester);
  });

  testWidgets('the task picker switches task', (tester) async {
    await launch(tester);
    await tester.tap(find.text('Học tập'));
    await settle(tester);
    expect(find.text('Chọn task'), findsOneWidget);
    expect(find.text('15 phút × 2 cycle'), findsOneWidget);

    await tester.tap(find.text('Đọc'));
    await settle(tester);
    expect(find.text('Chọn task'), findsNothing);
    expect(find.text('15:00'), findsOneWidget);
    expect(find.text('Cycle 1/2'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a new task can take a suggested split', (tester) async {
    final app = await launch(tester);
    await tester.tap(find.text('Học tập'));
    await settle(tester);
    await tester.tap(find.text('Task mới'));
    await settle(tester);

    await tester.enterText(find.byType(EditableText).first, 'TOEIC');
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('split-total')),
      200,
      scrollable: find
          .descendant(
            of: find.byType(TaskEditorScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.enterText(find.byKey(const ValueKey('split-total')), '30-40');
    await tester.pump();
    expect(find.text('1×30m = 30m'), findsOneWidget);
    expect(find.text('2×20m + 1 nghỉ 5m = 45m'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('even-2')),
      findsNothing,
      reason: '2×20m is already suggested above',
    );
    expect(find.byKey(const ValueKey('even-4')), findsOneWidget);

    final chip = find.byKey(const ValueKey('split-2×20m'));
    await tester.ensureVisible(chip);
    await tester.pump();
    await tester.tap(chip);
    await tester.pump();
    await tester.ensureVisible(find.byKey(const ValueKey('task-total')));
    await tester.pump();
    expect(
      find.text('Tổng: 2 × 20 phút = 40m tập trung · cả nghỉ ≈ 45m'),
      findsOneWidget,
    );

    await tester.tap(find.text('Lưu'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1)); // page and sheet close
    expect(find.text('Task mới'), findsNothing);
    expect(find.text('20:00'), findsOneWidget);
    expect(find.text('TOEIC'), findsOneWidget);
    expect(find.text('Cycle 1/2'), findsOneWidget);
    expect(app.tasks.tasks.map((t) => t.name), contains('TOEIC'));
    await close(tester);
  });

  testWidgets('a task needs a name', (tester) async {
    await launch(tester);
    await tester.tap(find.text('Học tập'));
    await settle(tester);
    await tester.tap(find.text('Task mới'));
    await settle(tester);
    await tester.tap(find.text('Lưu'));
    await tester.pump();
    expect(find.text('Đặt tên cho task'), findsOneWidget);
    await close(tester);
  });

  testWidgets('sounds follow the flow; the screen stays on while running', (
    tester,
  ) async {
    await launch(tester);
    final alerts = device.alerts;
    expect(alerts.screenOn, isFalse);

    await tester.tap(find.text('Bắt đầu'));
    await settle(tester);
    expect(alerts.screenOn, isTrue);
    await tester.tap(find.widgetWithText(FilledButton, 'Tạm dừng'));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Tiếp tục'));
    await settle(tester);
    await tester.pump(const Duration(minutes: 25));
    await settle(tester);
    expect(alerts.screenOn, isFalse, reason: 'waiting on the good-job card');
    await tester.tap(find.text('Nghỉ ngắn 5 phút'));
    await settle(tester);
    expect(alerts.screenOn, isTrue);
    await tester.pump(const Duration(minutes: 5));
    await settle(tester);
    await tester.tap(find.text('Bắt đầu'));
    await settle(tester);
    await holdToStop(tester);
    expect(alerts.cues, [
      TimerCue.start,
      TimerCue.pause,
      TimerCue.resume,
      TimerCue.focusDone,
      TimerCue.breakStart,
      TimerCue.breakOver,
      TimerCue.start,
      TimerCue.stop,
    ]);
    expect(alerts.screenOn, isFalse);
    await close(tester);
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
      await launch(tester, size: size, dpr: dpr);
      expect(tester.takeException(), isNull);
      expect(find.text('25:00'), findsOneWidget);

      await tester.tap(find.text('Bắt đầu'));
      await settle(tester);
      expect(tester.takeException(), isNull);

      await tester.tap(find.widgetWithText(FilledButton, 'Tạm dừng'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      await tester.tap(find.widgetWithText(FilledButton, 'Tiếp tục'));
      await settle(tester);

      await tester.pump(const Duration(minutes: 25));
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Làm tốt lắm!'), findsOneWidget);

      await tester.tap(find.text('Nghỉ ngắn 5 phút'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      await close(tester);
    });
  }

  // A phone on its side has little height: the details, the button row and
  // the hold bar each keep their own place (v1.0.0), also once a cycle is
  // done (v1.1.0). The camera is on one side: the clock stays centered.
  const sideways = <String, (Size, double)>{
    'Samsung': (Size(832, 384), 2.8125),
    'Samsung with its bars': (Size(780, 360), 2.8125),
    'wider phone': (Size(915, 412), 2.625),
    'iPad': (Size(1180, 820), 2),
    'small window': (Size(560, 320), 1),
  };
  for (final MapEntry(key: name, value: (size, dpr)) in sideways.entries) {
    testWidgets('on its side nothing overlaps: $name', (tester) async {
      // The longest details: cycles and a note that blocking has no
      // permission yet.
      device.blocker.current = const BlockerStatus();
      final phone = size.shortestSide < 600;
      if (phone) {
        tester.view.padding = FakeViewPadding(left: 36 * dpr, top: 24 * dpr);
      }
      final app = await launch(tester, size: size, dpr: dpr);
      app.blocker.setList(
        const BlockList().withApp(
          const BlockedApp(id: 'com.zhiliaoapp.musically', label: 'TikTok'),
        ),
      );
      final clock = tester.getRect(find.byType(RollingClock));
      expect(clock.center.dx, closeTo(size.width / 2, 1));

      await tester.tap(find.text('Bắt đầu'));
      await settle(tester);

      void expectApart(List<Finder> parts) {
        final rects = [for (final f in parts) tester.getRect(f)];
        for (var i = 0; i < rects.length; i++) {
          expect(rects[i].top, greaterThanOrEqualTo(0), reason: '${parts[i]}');
          expect(rects[i].bottom, lessThanOrEqualTo(size.height));
          for (var j = i + 1; j < rects.length; j++) {
            expect(
              rects[i].overlaps(rects[j]),
              isFalse,
              reason: '${parts[i]} ${rects[i]} and ${parts[j]} ${rects[j]}',
            );
          }
        }
      }

      final details = [
        find.text('Học tập · cycle 1/4'),
        find.byType(CycleDots),
        find.text('Chưa bật quyền chặn app'),
      ];
      final hold = [
        find.byType(LinearProgressIndicator),
        find.text('Giữ 10 giây để dừng'),
      ];
      expectApart([
        ...details,
        find.widgetWithText(FilledButton, 'Tạm dừng'),
        find.textContaining('tối đa'),
        ...hold,
      ]);

      await tester.tap(find.widgetWithText(FilledButton, 'Tạm dừng'));
      await settle(tester);
      expectApart([
        ...details,
        find.widgetWithText(FilledButton, 'Tiếp tục'),
        find.textContaining('Tự chạy tiếp sau'),
        ...hold,
      ]);

      // The cycle ends, a break, and back to idle in cycle 2: the banner
      // and "back to cycle 1" join the details and Start.
      await tester.tap(find.widgetWithText(FilledButton, 'Tiếp tục'));
      await settle(tester);
      await tester.pump(const Duration(minutes: 25));
      await settle(tester);
      await tester.tap(find.text('Nghỉ ngắn 5 phút'));
      await settle(tester);
      expectApart([
        find.textContaining('Tiếp theo: cycle 2/4'),
        find.byType(CycleDots),
        find.widgetWithText(FilledButton, 'Dừng nghỉ'),
      ]);
      await tester.pump(const Duration(minutes: 5));
      await settle(tester);
      expectApart([
        find.text('Học tập'),
        find.text('Cycle 2/4'),
        find.text('Hết giờ nghỉ · sẵn sàng chưa?'),
        find.widgetWithText(FilledButton, 'Bắt đầu'),
        find.widgetWithText(FilledButton, 'Về cycle 1'),
      ]);
      expect(tester.takeException(), isNull);
      await close(tester);
    });
  }

  testWidgets('dark mode renders', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await launch(tester);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Bắt đầu'));
    await settle(tester);
    expect(tester.takeException(), isNull);
    await close(tester);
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
