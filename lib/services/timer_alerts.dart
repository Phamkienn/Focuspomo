import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// While a focus is paused: when the pause runs out by itself, the alert
/// then, and what the running notification says once it counts down again.
@immutable
class PauseAlert {
  const PauseAlert({
    required this.until,
    required this.title,
    required this.body,
    required this.runningTitle,
    required this.runningText,
  });

  final DateTime until;
  final String title;
  final String body;
  final String runningTitle;
  final String runningText;
}

/// What the user sees and hears when a focus cycle or break ends.
abstract interface class TimerAlerts {
  /// Asks for permission to show notifications (Android 13+, iOS).
  Future<void> requestPermission();

  /// A segment is running until [end]: show the countdown (Android) and
  /// schedule the "time's up" notification, replacing any earlier one.
  ///
  /// With [pause], the focus is paused: the running notification shows no
  /// countdown, an alert is due when the pause runs out, and [end] is when
  /// the focus ends if it then runs on by itself.
  Future<void> schedule({
    required DateTime end,
    required String runningTitle,
    required String runningText,
    required String doneTitle,
    required String doneBody,
    PauseAlert? pause,
  });

  /// Nothing is running: remove the countdown and the scheduled alert.
  Future<void> cancel();

  /// The segment ended while the app is open: a vibration and, where the
  /// app makes it (Windows), a sound.
  void ring({bool sound = true, bool haptics = true});
}

/// Native notifications on Android and iOS (channel "pomo/notify", see
/// MainActivity.kt / AppDelegate.swift). Windows has no background alert:
/// the app plays the system sound when the timer ends.
class PlatformTimerAlerts implements TimerAlerts {
  const PlatformTimerAlerts();

  static const _channel = MethodChannel('pomo/notify');

  static bool get _native => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  @override
  Future<void> requestPermission() async {
    if (!_native) return;
    await _call('requestPermission');
  }

  @override
  Future<void> schedule({
    required DateTime end,
    required String runningTitle,
    required String runningText,
    required String doneTitle,
    required String doneBody,
    PauseAlert? pause,
  }) async {
    if (!_native) return;
    await _call('schedule', {
      'endMs': end.millisecondsSinceEpoch,
      'runningTitle': runningTitle,
      'runningText': runningText,
      'doneTitle': doneTitle,
      'doneBody': doneBody,
      if (pause != null) ...{
        'pauseUntilMs': pause.until.millisecondsSinceEpoch,
        'pauseTitle': pause.title,
        'pauseBody': pause.body,
        'resumedTitle': pause.runningTitle,
        'resumedText': pause.runningText,
      },
    });
  }

  @override
  Future<void> cancel() async {
    if (!_native) return;
    await _call('cancel');
  }

  @override
  void ring({bool sound = true, bool haptics = true}) {
    if (haptics) HapticFeedback.heavyImpact();
    // Mobile platforms ignore this; their notification makes the sound.
    if (sound) SystemSound.play(SystemSoundType.alert);
  }

  /// A failing notification must never break the timer.
  static Future<void> _call(String method, [Object? arguments]) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } on PlatformException catch (e) {
      // Debug builds only: release builds write nothing to the system log.
      if (kDebugMode) debugPrint('pomo/notify $method failed: ${e.code}');
    } on MissingPluginException {
      // Running somewhere without the native side (e.g. tests).
    }
  }
}
