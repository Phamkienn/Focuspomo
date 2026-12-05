import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pomo/app_services.dart';
import 'package:pomo/core/clock.dart';
import 'package:pomo/data/key_store.dart';
import 'package:pomo/data/pomo_database.dart';
import 'package:pomo/services/timer_alerts.dart';

/// Records what the app asked the notification layer to do.
class FakeAlerts implements TimerAlerts {
  final calls = <String>[];
  DateTime? end;
  String? runningTitle;
  String? doneTitle;
  String? doneBody;
  PauseAlert? pause;
  int rings = 0;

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
    this.doneTitle = doneTitle;
    this.doneBody = doneBody;
  }

  @override
  Future<void> cancel() async {
    calls.add('cancel');
    end = null;
    pause = null;
  }

  /// The sound and vibration flags of the last [ring].
  (bool, bool)? lastRing;

  @override
  void ring({bool sound = true, bool haptics = true}) {
    rings++;
    lastRing = (sound, haptics);
  }
}

/// A data folder and key that outlive one [AppServices], to test restarts.
class TestDevice {
  TestDevice() : dir = Directory.systemTemp.createTempSync('pomo_app_test') {
    addTearDown(() => dir.deleteSync(recursive: true));
  }

  final Directory dir;
  final keys = MemoryKeyStore();
  final alerts = FakeAlerts();

  /// Opens the app's services like a fresh start of the app would.
  Future<AppServices> open({Clock clock = const SystemClock()}) async {
    final db = await PomoDatabase.openIn(dir, keys: keys);
    return AppServices.fromDatabase(
      db,
      alerts: alerts,
      clock: clock,
      device: 'test',
    );
  }
}
