// Renders screenshots of the app for docs/screenshots and the app icon master.
// Not part of the normal test run. Regenerate with:
//
//   flutter test test_preview --update-goldens
//
@Tags(['preview'])
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pomo/app.dart';
import 'package:pomo/app_services.dart';
import 'package:pomo/core/clock.dart';
import 'package:pomo/domain/block_list.dart';
import 'package:pomo/domain/focus_session.dart';
import 'package:pomo/domain/task.dart';
import 'package:pomo/features/notion/focus_log.dart';
import 'package:pomo/features/blocker/block_list_screen.dart';
import 'package:pomo/features/notion/notion_screen.dart';
import 'package:pomo/features/settings/settings_screen.dart';
import 'package:pomo/services/app_blocker.dart';
import 'package:pomo/theme/tokens.dart';

import '../test/support/fake_focus_log.dart';
import '../test/support/fake_schedule.dart';
import '../test/support/test_app.dart';
import 'icon_painter.dart';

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

/// Frame by frame, so animations and the pile really run.
Future<void> frames(WidgetTester tester, int ms) async {
  await tester.pump();
  for (var t = 0; t < ms; t += 50) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  setUpAll(_loadFonts);

  const shots = <String, (Size, double, Brightness)>{
    'phone-light': (Size(384, 832), 3, Brightness.light),
    'phone-dark': (Size(384, 832), 3, Brightness.dark),
    'ipad-landscape': (Size(1180, 820), 2, Brightness.light),
    'phone-landscape': (Size(832, 384), 3, Brightness.light),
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

  // Turned sideways: the clock fills the short side (v0.7.0).
  for (final (name, size, dpr) in [
    ('phone-landscape-focus', const Size(832, 384), 3.0),
    ('ipad-landscape-focus', const Size(1180, 820), 2.0),
  ]) {
    testWidgets('screenshot $name', (tester) async {
      final services = await launch(tester, size, dpr, Brightness.light);
      // The phone blocks two apps: its details are the longest (v1.0.0).
      if (name.startsWith('phone')) {
        services.blocker.setList(
          const BlockList()
              .withApp(
                BlockedApp(id: 'com.zhiliaoapp.musically', label: 'TikTok'),
              )
              .withApp(
                BlockedApp(id: 'com.google.android.youtube', label: 'YouTube'),
              ),
        );
      }
      await tester.tap(find.text('Bắt đầu'));
      await tester.pump();
      await tester.pump(const Duration(minutes: 7, seconds: 12));
      await tester.pump(const Duration(milliseconds: 400));
      await shoot(name);
      if (name.startsWith('phone')) {
        await tester.tap(find.widgetWithText(FilledButton, 'Tạm dừng'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 48));
        await tester.pump(const Duration(milliseconds: 400));
        await shoot('phone-landscape-paused');
      }
      await close(tester, services);
    });
  }

  // Back to idle after a cycle and a break: the banner and "Về cycle 1"
  // fit beside Start on a phone on its side (v1.1.0).
  for (final (name, size, dpr) in [
    ('phone-landscape-next', const Size(832, 384), 3.0),
    ('ipad-landscape-next', const Size(1180, 820), 2.0),
  ]) {
    testWidgets('screenshot $name', (tester) async {
      final services = await launch(tester, size, dpr, Brightness.light);
      await tester.tap(find.text('Bắt đầu'));
      await tester.pump();
      await tester.pump(const Duration(minutes: 25, seconds: 2));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Nghỉ ngắn 5 phút'));
      await tester.pump();
      await tester.pump(const Duration(minutes: 5, seconds: 2));
      await frames(tester, 1500);
      await shoot(name);
      await close(tester, services);
    });
  }

  // A pause for an interruption.
  testWidgets('screenshot phone paused', (tester) async {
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
    await tester.tap(find.widgetWithText(FilledButton, 'Tạm dừng'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 48));
    await tester.pump(const Duration(milliseconds: 400));
    await shoot('phone-paused');
    await close(tester, services);
  });

  // The app blocker: the block list and a strict focus that blocks.
  testWidgets('screenshot phone blocker', (tester) async {
    tester.view.physicalSize = const Size(384, 832) * 3;
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final device = TestDevice();
    device.blocker.installed = const [
      PickableApp(id: 'com.zhiliaoapp.musically', label: 'TikTok'),
      PickableApp(id: 'com.google.android.youtube', label: 'YouTube'),
      PickableApp(id: 'com.facebook.katana', label: 'Facebook'),
      PickableApp(id: 'com.instagram.android', label: 'Instagram'),
      PickableApp(id: 'com.android.chrome', label: 'Chrome'),
      PickableApp(id: 'com.samsung.android.app.notes', label: 'Samsung Notes'),
      PickableApp(id: 'com.spotify.music', label: 'Spotify'),
      PickableApp(id: 'com.zing.zalo', label: 'Zalo'),
    ];
    final services = await device.open();
    services.blocker.setList(
      const BlockList()
          .withApp(BlockedApp(id: 'com.zhiliaoapp.musically', label: 'TikTok'))
          .withApp(
            BlockedApp(id: 'com.google.android.youtube', label: 'YouTube'),
          ),
    );
    services.settings.update((s) => s.copyWith(strictBlock: true));
    await tester.pumpWidget(PomoApp(services: services));
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.byTooltip('Cài đặt'));
    await frames(tester, 800);
    final list = find.text('Danh sách chặn');
    await tester.scrollUntilVisible(
      list,
      120,
      scrollable: find
          .descendant(
            of: find.byType(SettingsScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(list);
    await frames(tester, 800);
    await shoot('phone-block-list');
    Navigator.of(tester.element(find.byType(BlockListScreen))).pop();
    await frames(tester, 600);
    await tester.tap(find.byTooltip('Về đồng hồ'));
    await frames(tester, 800);

    await tester.tap(find.text('Bắt đầu'));
    await tester.pump();
    await tester.pump(const Duration(minutes: 7, seconds: 12));
    await tester.pump(const Duration(milliseconds: 400));
    await shoot('phone-blocking');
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

  // A week of made-up history on a fixed day (Friday 4 December 2026,
  // 15:20), for the pile, the summary and the calendar.
  Future<AppServices> launchWithHistory(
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
    final services = await TestDevice().open(
      clock: FakeClock(DateTime(2026, 12, 4, 15, 20)),
    );
    final study = services.tasks.tasks[0];
    final read = services.tasks.tasks[1];
    final english = services.tasks.create(
      const PomoTask(id: '', name: 'Tiếng Anh', colorValue: 0xFFE98D42),
    );
    final code = services.tasks.create(
      const PomoTask(id: '', name: 'Lập trình', colorValue: 0xFFE8BD4D),
    );
    var n = 0;
    void add(
      PomoTask t,
      int day,
      int h,
      int m,
      int minutes, [
      bool stop = false,
    ]) {
      final start = DateTime(2026, 12, 4 + day, h, m);
      services.sessions.add(
        FocusSession(
          id: 's${n++}',
          taskId: t.id,
          taskName: t.name,
          taskColor: t.colorValue,
          start: start.toUtc(),
          end: start.add(Duration(minutes: minutes)).toUtc(),
          plannedSeconds: minutes * 60,
          focusedSeconds: minutes * 60,
          result: stop ? SessionResult.stopped : SessionResult.completed,
          cycle: 1,
          totalCycles: 4,
          device: 'test',
        ),
      );
    }

    add(study, 0, 8, 30, 25);
    add(study, 0, 9, 0, 25);
    add(study, 0, 9, 30, 25);
    add(read, 0, 10, 15, 15);
    add(english, 0, 11, 0, 50);
    add(code, 0, 13, 30, 25, true);
    add(code, 0, 14, 0, 55);
    for (var d = 1; d <= 4; d++) {
      add(study, -d, 7 + d, 0, 25);
      add(study, -d, 8 + d, 30, 45);
      add(read, -d, 12, 10 * d, 15);
      add(english, -d, 14 + d % 2, 0, 30 + 5 * d, d == 2);
      add(code, -d, 16, 0, 60);
    }
    await tester.pumpWidget(PomoApp(services: services));
    await frames(tester, 6000); // the pile settles
    return services;
  }

  testWidgets('screenshot phone screens with history', (tester) async {
    final services = await launchWithHistory(
      tester,
      const Size(384, 832),
      3,
      Brightness.light,
    );
    await shoot('phone-pile');

    // Tap the digits: the duration ruler.
    await tester.tap(find.text('25:00'));
    await frames(tester, 700);
    await shoot('phone-ruler');
    await tester.tap(find.text('Xong'));
    await frames(tester, 700);

    await tester.tap(find.byTooltip('Thống kê'));
    await frames(tester, 1600);
    await shoot('phone-summary');
    await tester.tap(find.byTooltip('Đóng thống kê'));
    await frames(tester, 800);

    await tester.tap(find.byTooltip('Lịch'));
    await frames(tester, 1200);
    await shoot('phone-calendar');
    // Three back-to-back sessions: one block, then its list.
    await tester.tap(find.bySemanticsLabel(RegExp('^Học tập, 08:30')));
    await frames(tester, 800);
    await shoot('phone-session-group');
    await tester.tapAt(const Offset(192, 60));
    await frames(tester, 800);
    await tester.tap(find.bySemanticsLabel(RegExp('^Tiếng Anh, 11:00')));
    await frames(tester, 800);
    await shoot('phone-session-edit');
    await close(tester, services);
  });

  testWidgets('screenshot phone settings', (tester) async {
    final services = await launch(
      tester,
      const Size(384, 832),
      3,
      Brightness.light,
    );
    await tester.tap(find.byTooltip('Cài đặt'));
    await frames(tester, 800);
    await shoot('phone-settings');
    await close(tester, services);
  });

  testWidgets('screenshot ipad calendar and summary', (tester) async {
    final services = await launchWithHistory(
      tester,
      const Size(1180, 820),
      2,
      Brightness.light,
    );
    await tester.tap(find.byTooltip('Lịch'));
    await frames(tester, 1200);
    await shoot('ipad-calendar');
    await tester.tap(find.byTooltip('Về đồng hồ'));
    await frames(tester, 800);
    await tester.tap(find.byTooltip('Thống kê'));
    await frames(tester, 1600);
    await shoot('ipad-summary');
    await close(tester, services);
  });

  // Notion (Phase 3), with a made-up schedule.
  Future<AppServices> launchWithNotion(
    WidgetTester tester,
    Size size,
    double dpr, {
    bool connect = true,
    bool focusLog = false,
  }) async {
    tester.view.physicalSize = size * dpr;
    tester.view.devicePixelRatio = dpr;
    addTearDown(tester.view.reset);
    final device = TestDevice();
    final schedule = FakeSchedule(device.notion);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (focusLog) {
      // Two sessions done earlier on the iPad, already in the Focus Log.
      final log = FakeFocusLog(schedule);
      for (final (i, (name, minutes)) in [('Đọc', 25), ('Nghe', 15)].indexed) {
        final end = now.subtract(Duration(hours: 3 - i));
        final s = FocusSession(
          id: 'ipad-session-$i',
          taskId: null,
          taskName: name,
          taskColor: i == 0 ? 0xFF6B9BD2 : 0xFF7BC47F,
          start: end.subtract(Duration(minutes: minutes)),
          end: end,
          plannedSeconds: minutes * 60,
          focusedSeconds: minutes * 60,
          result: SessionResult.completed,
          cycle: i + 1,
          totalCycles: 2,
          device: 'ios',
        );
        final id = '${i + 1}' * 32;
        log.rows[id] = FakeLogRow(id, '2026-12-01T00:00:00.000Z')
          ..set(LogRows.properties(s), FocusLog.columns);
      }
    }
    schedule
      ..add(
        'W2 · Reading + Listening',
        today,
        types: ['🔤 Vocabulary', '🎧 Listening'],
        todos: [
          'Block 1 · Vocabulary (15–20 min): 20 new cards',
          'Block 2 · Listening (10–15 min): short talks',
          'Block 3 · Reading drill (30–40 min): two passages',
        ],
      )
      ..add(
        'Foundation: finish the word deck',
        today.subtract(const Duration(days: 3)),
        end: today.add(const Duration(days: 17)),
        status: 'In progress',
      )
      // Other days, for the calendar.
      ..add(
        'W2 · Listening focus',
        today.subtract(const Duration(days: 1)),
        status: 'Done',
        types: ['🎧 Listening'],
        todos: [
          'Block 1 · Listening (20 min): long talks',
          'Block 2 · Vocabulary (15 min)',
        ],
      )
      ..add(
        'W2 · Evening mock',
        today.add(const Duration(days: 1)),
        at: today.add(const Duration(days: 1, hours: 19)),
        types: ['📝 Mock Test'],
        todos: ['Full Mock Test (2h)'],
      )
      ..add(
        'W2 · Review',
        today.add(const Duration(days: 2)),
        types: ['🔤 Vocabulary', '🎧 Listening'],
        todos: [
          'Block 1 · Vocabulary (15 min)',
          'Block 2 · Listening (20 min)',
          'Block 3 · Reading drill (30 min)',
        ],
      );
    final services = await device.open();
    if (connect) {
      final check = await services.notion.check(FakeSchedule.token);
      await services.notion.connect(FakeSchedule.token, check);
      final entry = services.notion.today().today.single;
      final reading = services.tasks.tasks.firstWhere((t) => t.name == 'Đọc');
      services.notion.rememberTag('Reading drill', reading);
      // As if Block 1 was done earlier today.
      services.notion.blockDone(
        services.notion.plan(entry, [entry.blocks.first])!,
        0,
      );
    }
    await tester.pumpWidget(PomoApp(services: services));
    await tester.pump(const Duration(milliseconds: 400));
    return services;
  }

  testWidgets('screenshot phone notion', (tester) async {
    var services = await launchWithNotion(
      tester,
      const Size(384, 832),
      3,
      connect: false,
    );
    final context = tester.element(find.byTooltip('Cài đặt'));
    unawaited(openNotion(context));
    await frames(tester, 600);
    await shoot('phone-notion-setup');
    await close(tester, services);

    services = await launchWithNotion(
      tester,
      const Size(384, 832),
      3,
      focusLog: true,
    );
    await services.notion.sync(force: true);
    unawaited(openNotion(tester.element(find.byTooltip('Cài đặt'))));
    await frames(tester, 600);
    await shoot('phone-notion-connected');
    await close(tester, services);

    services = await launchWithNotion(tester, const Size(384, 832), 3);
    await tester.tap(find.byTooltip('Hôm nay (Notion)'));
    await frames(tester, 800);
    await shoot('phone-today');
    await tester.tap(find.text('Bắt đầu cả buổi'));
    await frames(tester, 1400);
    await shoot('phone-session');
    await close(tester, services);
  });

  testWidgets('screenshot calendar with the notion plan', (tester) async {
    var services = await launchWithNotion(tester, const Size(384, 832), 3);
    await tester.tap(find.byTooltip('Lịch'));
    await frames(tester, 1200);
    await shoot('phone-calendar-plan');
    await close(tester, services);

    services = await launchWithNotion(tester, const Size(1180, 820), 2);
    await tester.tap(find.byTooltip('Lịch'));
    await frames(tester, 1200);
    await shoot('ipad-calendar-plan');
    await close(tester, services);
  });

  testWidgets('screenshot ipad today', (tester) async {
    final services = await launchWithNotion(tester, const Size(1180, 820), 2);
    await tester.tap(find.byTooltip('Hôm nay (Notion)'));
    await frames(tester, 800);
    await shoot('ipad-today');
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
