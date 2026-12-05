import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pomo/app.dart';
import 'package:pomo/app_services.dart';
import 'package:pomo/domain/block_list.dart';
import 'package:pomo/domain/timer_engine.dart';
import 'package:pomo/features/blocker/block_list_screen.dart';
import 'package:pomo/features/settings/settings_screen.dart';
import 'package:pomo/services/app_blocker.dart';

import '../support/test_app.dart';

const tiktok = PickableApp(id: 'com.zhiliaoapp.musically', label: 'TikTok');
const notes = PickableApp(id: 'com.samsung.android.app.notes', label: 'Notes');
const phone = PickableApp(
  id: 'com.samsung.android.dialer',
  label: 'Điện thoại',
  alwaysAllowed: true,
);

Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  late TestDevice device;
  AppServices? services;

  Future<AppServices> launch(
    WidgetTester tester, {
    BlockerPlatform platform = BlockerPlatform.android,
    void Function(FakeAppBlocker)? setUp,
  }) async {
    tester.view.physicalSize = const Size(360, 780) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    device = TestDevice(platform: platform);
    setUp?.call(device.blocker);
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

  Future<void> reveal(
    WidgetTester tester,
    Finder finder, {
    Type? within,
  }) async {
    await tester.scrollUntilVisible(
      finder,
      120,
      scrollable: find
          .descendant(
            of: find.byType(within ?? SettingsScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
    await tester.pump();
  }

  Future<void> openBlockList(WidgetTester tester) async {
    await reveal(tester, find.text('Danh sách chặn'));
    await tester.tap(find.text('Danh sách chặn'));
    await settle(tester);
    expect(find.byType(BlockListScreen), findsOneWidget);
  }

  Future<void> leaveBlockList(WidgetTester tester) async {
    Navigator.of(tester.element(find.byType(BlockListScreen))).pop();
    await settle(tester);
  }

  Future<void> hold(WidgetTester tester, String label, Duration time) async {
    final gesture = await tester.startGesture(
      tester.getCenter(find.text(label)),
    );
    await tester.pump();
    await tester.pump(time);
    await gesture.up();
    await settle(tester);
  }

  group('Samsung', () {
    testWidgets('the setup guide shows the steps and the live status', (
      tester,
    ) async {
      final app = await launch(
        tester,
        setUp: (b) => b.current = const BlockerStatus(restricted: true),
      );
      await openSettings(tester);
      await reveal(tester, find.text('Quyền chặn app'));
      expect(find.text('Chưa bật · chạm để xem cách bật'), findsOneWidget);

      await tester.tap(find.text('Quyền chặn app'));
      await settle(tester);
      expect(find.text('Bật chặn app'), findsOneWidget);
      expect(find.text('Nếu thấy “Cài đặt bị hạn chế”'), findsOneWidget);
      expect(find.textContaining('không dùng Internet'), findsOneWidget);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Mở Trợ năng'));
      await tester.tap(
        find.widgetWithText(OutlinedButton, 'Mở thông tin ứng dụng').first,
      );
      expect(device.blocker.opened, ['accessibility', 'appInfo']);

      // Back from the system settings with the service on.
      device.blocker.current = const BlockerStatus(
        allowed: true,
        running: true,
        restricted: true,
      );
      app.blocker.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await settle(tester);
      expect(find.textContaining('Đã bật. Pomo sẽ chặn'), findsOneWidget);
      expect(find.text('Nếu thấy “Cài đặt bị hạn chế”'), findsNothing);
      expect(find.text('Bật dịch vụ Trợ năng của Pomo (xong)'), findsOneWidget);
      await close(tester);
    });

    testWidgets('apps are picked from suggestions and the rest', (
      tester,
    ) async {
      final app = await launch(
        tester,
        setUp: (b) => b.installed = [tiktok, notes, phone],
      );
      await openSettings(tester);
      await openBlockList(tester);
      expect(find.text('Gợi ý'), findsOneWidget);
      expect(find.text('Tất cả app'), findsOneWidget);
      expect(find.text('Luôn cho phép'), findsOneWidget);
      expect(find.text('Đang chọn (1)'), findsNothing);

      await tester.tap(find.text('TikTok'));
      await settle(tester);
      expect(find.text('Đang chọn (1)'), findsOneWidget);
      expect(app.blocker.list.ids, {tiktok.id});

      // Always-allowed apps cannot be picked.
      await tester.tap(find.text('Điện thoại'));
      await settle(tester);
      expect(app.blocker.list.ids, {tiktok.id});

      await tester.enterText(find.byType(TextField), 'not');
      await settle(tester);
      expect(find.text('Notes'), findsOneWidget);
      expect(find.text('TikTok'), findsNothing);
      await tester.tap(find.text('Notes'));
      await settle(tester);
      expect(app.blocker.list.length, 2);

      await leaveBlockList(tester);
      expect(find.text('2 app'), findsOneWidget);
      await close(tester);
    });

    void blockTikTok(AppServices app) => app.blocker.setList(
      const BlockList().withApp(
        const BlockedApp(id: 'com.zhiliaoapp.musically', label: 'TikTok'),
      ),
    );

    testWidgets('strict mode: a focus stops only after a 10 s hold', (
      tester,
    ) async {
      final app = await launch(tester);
      blockTikTok(app);
      app.settings.update((s) => s.copyWith(strictBlock: true));
      await tester.tap(find.text('Bắt đầu'));
      await settle(tester);
      expect(app.blocker.strictNow, isTrue);
      expect(find.text('Đang chặn 1 app · nghiêm ngặt'), findsOneWidget);
      expect(find.text('Giữ để dừng'), findsNothing);

      await hold(tester, 'Giữ 10 giây để dừng', const Duration(seconds: 2));
      expect(app.timer.state.phase, TimerPhase.focus);
      await hold(tester, 'Giữ 10 giây để dừng', const Duration(seconds: 11));
      expect(app.timer.state.phase, isNot(TimerPhase.focus));
      expect(app.blocker.session, isNull);
      expect(device.blocker.session, isNull);
      await close(tester);
    });

    testWidgets('strict mode in a blocked break: nothing can be loosened', (
      tester,
    ) async {
      final app = await launch(tester, setUp: (b) => b.installed = [tiktok]);
      blockTikTok(app);
      app.settings.update(
        (s) => s.copyWith(strictBlock: true, blockInBreaks: true),
      );
      await tester.tap(find.text('Bắt đầu'));
      await settle(tester);
      await tester.pump(const Duration(minutes: 25));
      await settle(tester);
      await tester.tap(find.text('Nghỉ ngắn 5 phút'));
      await settle(tester);
      expect(app.blocker.strictNow, isTrue);
      expect(find.text('Đang chặn 1 app · nghiêm ngặt'), findsOneWidget);
      expect(find.text('Dừng nghỉ'), findsNothing);
      expect(find.text('Giữ 10 giây để dừng nghỉ'), findsOneWidget);

      // Breaks may visit the other pages.
      await tester.flingFrom(const Offset(60, 400), const Offset(300, 0), 1500);
      await settle(tester);
      expect(find.byType(SettingsScreen), findsOneWidget);
      await reveal(tester, find.text('Nghiêm ngặt'));
      expect(
        find.text('Đang chặn nghiêm ngặt · đổi sau khi hết phiên'),
        findsOneWidget,
      );
      await tester.tap(find.text('Nghiêm ngặt'));
      await tester.tap(find.text('Chặn cả lúc nghỉ'));
      await settle(tester);
      expect(app.settings.value.strictBlock, isTrue);
      expect(app.settings.value.blockInBreaks, isTrue);

      await openBlockList(tester);
      expect(find.textContaining('chế độ nghiêm ngặt'), findsOneWidget);
      await tester.tap(find.text('TikTok'));
      await settle(tester);
      expect(app.blocker.list.length, 1);
      await leaveBlockList(tester);

      await tester.tap(find.byTooltip('Về đồng hồ'));
      await settle(tester);
      await hold(
        tester,
        'Giữ 10 giây để dừng nghỉ',
        const Duration(seconds: 11),
      );
      expect(app.timer.state.phase, TimerPhase.idle);
      expect(app.blocker.strictNow, isFalse);
      await close(tester);
    });

    testWidgets('a focus without permission says so', (tester) async {
      final app = await launch(
        tester,
        setUp: (b) => b.current = const BlockerStatus(),
      );
      blockTikTok(app);
      await tester.tap(find.text('Bắt đầu'));
      await settle(tester);
      expect(find.text('Chưa bật quyền chặn app'), findsOneWidget);
      // The usual short hold without strict mode.
      expect(find.text('Giữ để dừng'), findsOneWidget);
      await close(tester);
    });

    testWidgets('a task can be left unblocked', (tester) async {
      final app = await launch(tester);
      await tester.tap(find.text('Học tập'));
      await settle(tester);
      await tester.tap(find.byTooltip('Sửa Học tập'));
      await settle(tester);
      await tester.tap(find.text('Chặn app khi tập trung'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Lưu'));
      await settle(tester);
      expect(app.tasks.byId(app.timer.task.id)!.blockApps, isFalse);
      await close(tester);
    });
  });

  group('iPad', () {
    testWidgets('no block list; a reminder to turn on Focus', (tester) async {
      final app = await launch(tester, platform: BlockerPlatform.none);
      await openSettings(tester);
      await reveal(tester, find.text('Nhắc bật Tập trung'));
      expect(find.text('iPad không cho app chặn app khác'), findsOneWidget);
      expect(find.text('Danh sách chặn'), findsNothing);
      await tester.tap(find.byTooltip('Về đồng hồ'));
      await settle(tester);

      await tester.tap(find.text('Bắt đầu'));
      await settle(tester);
      expect(find.textContaining('Nhớ bật Tập trung (Focus)'), findsOneWidget);
      await tester.tap(find.text('Không nhắc nữa'));
      await settle(tester);
      expect(app.settings.value.focusReminder, isFalse);
      await close(tester);
    });

    testWidgets('the task editor has no block switch', (tester) async {
      await launch(tester, platform: BlockerPlatform.none);
      await tester.tap(find.text('Học tập'));
      await settle(tester);
      await tester.tap(find.byTooltip('Sửa Học tập'));
      await settle(tester);
      expect(find.text('Chặn app khi tập trung'), findsNothing);
      await close(tester);
    });
  });

  group('Windows', () {
    testWidgets('programs and title words', (tester) async {
      final app = await launch(
        tester,
        platform: BlockerPlatform.windows,
        setUp: (b) => b.installed = [
          const PickableApp(id: 'notion.exe', label: 'Notion'),
          const PickableApp(
            id: 'explorer.exe',
            label: 'File Explorer',
            alwaysAllowed: true,
          ),
        ],
      );
      await openSettings(tester);
      expect(find.text('Quyền chặn app'), findsNothing);
      await openBlockList(tester);
      expect(find.text('Đang mở'), findsOneWidget);
      expect(find.text('Notion'), findsOneWidget);
      expect(find.text('File Explorer'), findsNothing);
      expect(find.text('Steam'), findsOneWidget, reason: 'a suggestion');

      await tester.tap(find.text('Notion'));
      await settle(tester);
      expect(app.blocker.list.ids, {'notion.exe'});

      final exe = find.widgetWithText(TextField, 'Tên chương trình');
      await reveal(tester, exe, within: BlockListScreen);
      await tester.enterText(exe, 'explorer');
      await tester.tap(find.widgetWithText(FilledButton, 'Thêm').first);
      await settle(tester);
      expect(
        find.text('Chương trình của hệ thống, không chặn được'),
        findsOneWidget,
      );
      await tester.enterText(exe, r'C:\Games\Valorant.EXE');
      await tester.tap(find.widgetWithText(FilledButton, 'Thêm').first);
      await settle(tester);
      expect(app.blocker.list.ids, {'notion.exe', 'valorant.exe'});
      expect(
        app.blocker.list.apps.map((a) => a.label),
        containsAll(['Notion', 'Valorant']),
      );

      final chip = find.widgetWithText(ActionChip, 'YouTube');
      await reveal(tester, chip, within: BlockListScreen);
      await tester.tap(chip);
      await settle(tester);
      expect(app.blocker.list.keywords, ['YouTube']);
      expect(find.widgetWithText(InputChip, 'YouTube'), findsOneWidget);

      await leaveBlockList(tester);
      expect(find.text('2 app · 1 từ khoá'), findsOneWidget);
      await close(tester);
    });

    testWidgets('a blocked program shows a short notice', (tester) async {
      await launch(tester, platform: BlockerPlatform.windows);
      device.blocker.block('Discord');
      await settle(tester);
      expect(
        find.text('Đã chặn Discord · quay lại tập trung nhé'),
        findsOneWidget,
      );
      await close(tester);
    });
  });

  test('program names from what people type', () {
    expect(BlockList.exeName('Discord'), 'discord.exe');
    expect(BlockList.exeName(r' C:\Riot Games\League.EXE '), 'league.exe');
    expect(BlockList.exeName('steam.exe'), 'steam.exe');
    expect(BlockList.exeName('  '), isNull);
    expect(BlockList.exeName('.exe'), isNull);
    expect(BlockList.exeName('a|b'), isNull);
    expect(BlockList.exeLabel('epicgameslauncher.exe'), 'Epic Games');
    expect(BlockList.exeLabel('valorant.exe'), 'Valorant');
  });
}
