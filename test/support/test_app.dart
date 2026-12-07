import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pomo/app_services.dart';
import 'package:pomo/core/clock.dart';
import 'package:pomo/data/key_store.dart';
import 'package:pomo/data/pomo_database.dart';
import 'package:pomo/data/token_store.dart';
import 'package:pomo/domain/block_list.dart';
import 'package:pomo/services/app_blocker.dart';
import 'package:pomo/services/timer_alerts.dart';

import 'fake_notion.dart';

/// Records what the app asked the notification layer to do.
class FakeAlerts implements TimerAlerts {
  final calls = <String>[];
  DateTime? end;
  String? runningTitle;
  String? runningText;
  String? doneTitle;
  String? doneBody;
  PauseAlert? pause;

  /// Every cue so far, in order.
  final cues = <TimerCue>[];

  /// Time's-up cues (what used to be a ring).
  int get rings => cues.where((c) => c.alert).length;

  /// Whether the screen is kept on now.
  bool screenOn = false;

  @override
  Future<void> requestPermission() async => calls.add('permission');

  @override
  Future<void> schedule({
    required DateTime end,
    required String runningTitle,
    required String runningText,
    required String doneTitle,
    required String doneBody,
    PauseAlert? pause,
  }) async {
    calls.add('schedule');
    this.pause = pause;
    this.end = end;
    this.runningTitle = runningTitle;
    this.runningText = runningText;
    this.doneTitle = doneTitle;
    this.doneBody = doneBody;
  }

  @override
  Future<void> cancel() async {
    calls.add('cancel');
    end = null;
    pause = null;
  }

  /// The sound and vibration flags of the last time's-up cue.
  (bool, bool)? lastRing;

  /// The sound flag of the last cue.
  bool? lastSound;

  @override
  void cue(TimerCue cue, {bool sound = true, bool haptics = true}) {
    cues.add(cue);
    lastSound = sound;
    if (cue.alert) lastRing = (sound, haptics);
  }

  @override
  void keepScreenOn(bool on) => screenOn = on;
}

/// A blocker that records what the app asked it to block.
class FakeAppBlocker implements AppBlocker {
  FakeAppBlocker({this.platform = BlockerPlatform.android});

  @override
  final BlockerPlatform platform;

  var current = const BlockerStatus(allowed: true, running: true);
  var installed = <PickableApp>[];
  final applied = <BlockSession?>[];
  final opened = <String>[];
  final _blocked = StreamController<String>.broadcast();

  /// The session blocked now.
  BlockSession? get session => applied.isEmpty ? null : applied.last;

  void block(String name) => _blocked.add(name);

  @override
  Future<BlockerStatus> status() async => current;

  @override
  Future<List<PickableApp>> apps() async => installed;

  @override
  Future<void> apply(BlockSession? session) async => applied.add(session);

  @override
  Future<void> openAccessibilitySettings() async => opened.add('accessibility');

  @override
  Future<void> openAppInfo() async => opened.add('appInfo');

  @override
  Stream<String> get blocked => _blocked.stream;

  @override
  void dispose() {}
}

/// A data folder and key that outlive one [AppServices], to test restarts.
class TestDevice {
  /// [platform]: Samsung by default; [BlockerPlatform.none] for an iPad.
  ///
  /// Devices given the same [notion] share one Notion; [name] is what the
  /// app stores as the device of each session.
  TestDevice({
    BlockerPlatform platform = BlockerPlatform.android,
    FakeNotion? notion,
    this.name = 'test',
  }) : dir = Directory.systemTemp.createTempSync('pomo_app_test'),
       blocker = FakeAppBlocker(platform: platform),
       notion = notion ?? FakeNotion() {
    addTearDown(() => dir.deleteSync(recursive: true));
  }

  final Directory dir;
  final keys = MemoryKeyStore();
  final alerts = FakeAlerts();

  /// This device's Notion token, and the Notion it talks to.
  final notionTokens = MemoryTokenStore();
  final FakeNotion notion;
  final String name;
  final FakeAppBlocker blocker;

  /// Opens the app's services like a fresh start of the app would.
  Future<AppServices> open({Clock clock = const SystemClock()}) async {
    final db = await PomoDatabase.openIn(dir, keys: keys);
    return AppServices.fromDatabase(
      db,
      alerts: alerts,
      appBlocker: blocker,
      clock: clock,
      device: name,
      notionTokens: notionTokens,
      notionTransport: () => notion,
      notionSleep: (_) async {},
      notionSyncDelay: Duration.zero,
    );
  }
}
