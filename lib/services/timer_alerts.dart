import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'pomo_sounds.dart';
import 'timer_cue.dart';
import 'win32_device.dart';

export 'timer_cue.dart';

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

  /// [cue] just happened: its sound while the app is open, and for a
  /// time's-up a vibration. (In the background the notification alerts.)
  void cue(TimerCue cue, {bool sound = true, bool haptics = true});

  /// A focus or break is running: keep the screen on while Pomo is in
  /// front, so it does not go dark on the clock.
  void keepScreenOn(bool on);
}

/// Native notifications on Android and iOS (channel "pomo/notify", see
/// MainActivity.kt / AppDelegate.swift). Windows has no background alert:
/// the app's own sound plays when the timer ends.
class PlatformTimerAlerts implements TimerAlerts {
  PlatformTimerAlerts({PomoSounds? sounds})
    : _sounds = sounds ?? PomoSounds.forThisDevice();

  static const _channel = MethodChannel('pomo/notify');
  static const _screen = MethodChannel('pomo/screen');

  final PomoSounds _sounds;
  AppLifecycleListener? _lifecycle;
  bool _awake = false;
  bool? _awakeApplied;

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
  void cue(TimerCue cue, {bool sound = true, bool haptics = true}) {
    if (haptics && cue.alert) HapticFeedback.heavyImpact();
    if (!sound) return;
    // On a phone or tablet in the background the notification makes the
    // sound; Windows has none, so Pomo always plays its own there. Still on
    // screen but not in focus (the notification shade pulled down, Control
    // Center open) counts as on screen: the system skips its alert then.
    final state = WidgetsBinding.instance.lifecycleState;
    final onScreen =
        state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    if (_native && !onScreen) return;
    _sounds.play(cue);
  }

  @override
  void keepScreenOn(bool on) {
    _awake = on;
    if (!kIsWeb && Platform.isWindows) {
      // Only while Pomo's window is in front.
      _lifecycle ??= AppLifecycleListener(onStateChange: (_) => _applyAwake());
    }
    _applyAwake();
  }

  void _applyAwake() {
    final front =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    // Android and iOS only keep it on while Pomo is on screen anyway.
    final on = _awake && (_native || front);
    if (on == _awakeApplied) return;
    _awakeApplied = on;
    if (_native) {
      _invoke(_screen, 'keepOn', on);
    } else if (!kIsWeb && Platform.isWindows) {
      windowsKeepDisplayOn(on);
    }
  }

  static Future<void> _call(String method, [Object? arguments]) =>
      _invoke(_channel, method, arguments);

  /// A failing notification (or screen call) must never break the timer.
  static Future<void> _invoke(
    MethodChannel channel,
    String method, [
    Object? arguments,
  ]) async {
    try {
      await channel.invokeMethod<void>(method, arguments);
    } on PlatformException catch (e) {
      // Debug builds only: release builds write nothing to the system log.
      if (kDebugMode) debugPrint('${channel.name} $method failed: ${e.code}');
    } on MissingPluginException {
      // Running somewhere without the native side (e.g. tests).
    }
  }
}
