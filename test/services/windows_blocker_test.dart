import 'package:flutter_test/flutter_test.dart';
import 'package:pomo/domain/block_list.dart';
import 'package:pomo/services/app_blocker.dart';
import 'package:pomo/services/windows_blocker.dart';

class FakeWindowsApi implements WindowsApi {
  FrontWindow? window;
  var programs = <PickableApp>[];
  final minimized = <int>[];
  int shown = 0;
  bool fail = false;

  @override
  FrontWindow? front() {
    if (fail) throw StateError('no access');
    return window;
  }

  @override
  List<PickableApp> openPrograms() {
    if (fail) throw StateError('no access');
    return [...programs];
  }

  @override
  void minimize(int handle) => minimized.add(handle);

  @override
  void showPomo() => shown++;
}

final start = DateTime.utc(2026, 12, 5, 9);

BlockSession session({
  Set<String> ids = const {'discord.exe'},
  List<String> keywords = const ['YouTube'],
}) => BlockSession(
  until: start.add(const Duration(minutes: 25)),
  endsAt: start.add(const Duration(minutes: 25)),
  title: 'Học tập · cycle 1/4',
  ids: ids,
  keywords: keywords,
);

FrontWindow window(String exe, [String title = '', int handle = 1]) =>
    FrontWindow(handle: handle, exe: exe, title: title);

void main() {
  group('what is blocked', () {
    test('programs on the list, by file name', () {
      expect(blockedBy(session(), window('discord.exe', 'Discord')), 'Discord');
      expect(blockedBy(session(), window('code.exe', 'main.dart')), isNull);
    });

    test('title words, whatever the case', () {
      expect(
        blockedBy(session(), window('chrome.exe', 'Lo-fi - youtube - Chrome')),
        'YouTube',
      );
      expect(blockedBy(session(), window('', 'YOUTUBE')), 'YouTube');
      expect(blockedBy(session(), window('chrome.exe', 'Docs')), isNull);
    });

    test('never Pomo itself or the desktop', () {
      const own = FrontWindow(
        handle: 9,
        exe: 'discord.exe',
        title: 'YouTube',
        own: true,
      );
      expect(blockedBy(session(), own), isNull);
      expect(
        blockedBy(session(), window('explorer.exe', 'YouTube clips')),
        isNull,
      );
      expect(
        blockedBy(
          session(ids: {'explorer.exe'}),
          window('explorer.exe', 'Downloads'),
        ),
        isNull,
      );
    });
  });

  group('the watch', () {
    late FakeWindowsApi api;
    late DateTime now;
    late WindowsAppBlocker blocker;
    late List<String> notices;

    setUp(() {
      api = FakeWindowsApi();
      now = start.add(const Duration(minutes: 1));
      blocker = WindowsAppBlocker(
        api: api,
        now: () => now,
        // Tests call check() themselves.
        interval: const Duration(hours: 1),
      );
      notices = [];
      blocker.blocked.listen(notices.add);
      addTearDown(blocker.dispose);
    });

    test('a blocked window goes away and Pomo comes forward', () async {
      api.window = window('discord.exe', 'Discord', 7);
      await blocker.apply(session());
      await pumpEventQueue();
      expect(api.minimized, [7]);
      expect(api.shown, 1);
      expect(notices, ['Discord']);

      // Opened again at once: sent away again, one notice only.
      now = now.add(const Duration(seconds: 1));
      blocker.check();
      await pumpEventQueue();
      expect(api.minimized, [7, 7]);
      expect(notices, ['Discord']);

      // A while later it is news again.
      now = now.add(const Duration(seconds: 5));
      blocker.check();
      await pumpEventQueue();
      expect(notices, ['Discord', 'Discord']);
    });

    test('allowed windows are left alone', () async {
      api.window = window('code.exe', 'notes.md');
      await blocker.apply(session());
      blocker.check();
      expect(api.minimized, isEmpty);
      expect(api.shown, 0);
    });

    test('nothing happens without a session or after its end', () async {
      api.window = window('discord.exe', 'Discord');
      blocker.check();
      expect(api.minimized, isEmpty);

      await blocker.apply(session());
      expect(api.minimized, hasLength(1));
      await blocker.apply(null);
      blocker.check();
      expect(api.minimized, hasLength(1));

      await blocker.apply(session());
      now = start.add(const Duration(minutes: 25));
      blocker.check();
      blocker.check();
      expect(api.minimized, hasLength(2), reason: 'only the first check');
    });

    test('Windows refusing access is not an error', () async {
      api.fail = true;
      await blocker.apply(session());
      blocker.check();
      expect(api.minimized, isEmpty);
      expect(await blocker.apps(), isEmpty);
    });

    test('open programs come sorted by name', () async {
      api.programs = [
        const PickableApp(id: 'steam.exe', label: 'Steam'),
        const PickableApp(id: 'discord.exe', label: 'Discord'),
      ];
      expect((await blocker.apps()).map((a) => a.label), ['Discord', 'Steam']);
      expect((await blocker.status()).ready, isTrue);
    });
  });
}
