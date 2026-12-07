import 'dart:async';
import 'dart:io' show File, Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'timer_cue.dart';
import 'win32_device.dart';

/// Pomo's own sounds (assets/sounds, made from scratch by
/// tool/make_sounds.py), played by the platform itself: SoundPool on
/// Android, AVAudioPlayer on iOS, PlaySound on Windows. No audio library,
/// nothing leaves the device.
abstract class PomoSounds {
  const PomoSounds();

  factory PomoSounds.forThisDevice() {
    if (kIsWeb) return const _Silent();
    if (Platform.isAndroid || Platform.isIOS) return _ChannelSounds();
    if (Platform.isWindows) return const _WindowsSounds();
    return const _Silent();
  }

  /// The asset of each cue.
  static String asset(TimerCue cue) =>
      'assets/sounds/${switch (cue) {
        TimerCue.start => 'start',
        TimerCue.pause => 'pause',
        TimerCue.resume => 'resume',
        TimerCue.stop => 'stop',
        TimerCue.focusDone => 'focus_done',
        TimerCue.allDone => 'all_done',
        TimerCue.breakStart => 'break_start',
        TimerCue.breakOver => 'break_over',
      }}.wav';

  void play(TimerCue cue);
}

class _Silent extends PomoSounds {
  const _Silent();

  @override
  void play(TimerCue cue) {}
}

/// Android and iOS: channel "pomo/sound" (MainActivity.kt, AppDelegate.swift).
/// The sounds are loaded once, ahead of the first one, so it plays at once.
class _ChannelSounds extends PomoSounds {
  _ChannelSounds() {
    unawaited(
      _call('load', {
        for (final cue in TimerCue.values)
          PomoSounds.asset(cue): cue.alert ? 'alert' : 'ui',
      }),
    );
  }

  static const _channel = MethodChannel('pomo/sound');

  @override
  void play(TimerCue cue) => unawaited(_call('play', PomoSounds.asset(cue)));

  /// A sound that fails to play must never break the timer.
  static Future<void> _call(String method, Object arguments) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } on PlatformException catch (e) {
      if (kDebugMode) debugPrint('pomo/sound $method failed: ${e.code}');
    } on MissingPluginException {
      // Somewhere without the native side (e.g. tests).
    }
  }
}

/// Windows: the assets are plain files next to Pomo.exe.
class _WindowsSounds extends PomoSounds {
  const _WindowsSounds();

  @override
  void play(TimerCue cue) {
    final dir = File(Platform.resolvedExecutable).parent.path;
    final asset = PomoSounds.asset(cue).replaceAll('/', r'\');
    windowsPlayWav('$dir\\data\\flutter_assets\\$asset');
  }
}
