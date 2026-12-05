import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/services.dart';
import 'package:sensors_plus/sensors_plus.dart';

/// Where accelerometer readings come from (a fake in tests).
abstract interface class TiltSource {
  /// Readings in m/s², Android axes: x right, y up, z out of the screen;
  /// a phone standing upright reads about (0, 9.8, 0). Empty when the
  /// device has no sensor.
  Stream<(double, double, double)> readings();

  /// How far the screen's picture is turned against the device held the
  /// usual way up, in quarter turns: Android's display rotation, so 1 when
  /// the device is turned a quarter to the left (its right edge up) and the
  /// picture turned with it. Null when unknown.
  Future<int?> screenRotation();

  /// True where the system still answers [screenRotation] for the old way
  /// round for a moment after the screen has turned (iPad, iPhone: the
  /// usual way up is portrait there, so an even rotation is portrait).
  bool get rotationLags;
}

/// No sensor (Windows, tests): the pile falls straight down.
class NoTilt implements TiltSource {
  const NoTilt();

  @override
  Stream<(double, double, double)> readings() => const Stream.empty();

  @override
  Future<int?> screenRotation() async => 0;

  @override
  bool get rotationLags => false;
}

/// The phone or tablet accelerometer (Android and iOS; no permission needed).
class SensorTilt implements TiltSource {
  const SensorTilt();

  static const _screen = MethodChannel('pomo/screen');

  /// Sensors on Android and iOS only.
  static TiltSource forThisDevice() =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS)
      ? const SensorTilt()
      : const NoTilt();

  @override
  Stream<(double, double, double)> readings() =>
      accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval)
          .map((e) => (e.x, e.y, e.z))
          // A device without an accelerometer: just no tilt.
          .handleError((Object _) {});

  @override
  bool get rotationLags => !kIsWeb && Platform.isIOS;

  @override
  Future<int?> screenRotation() async {
    try {
      return await _screen.invokeMethod<int>('rotation');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}

/// Turns raw accelerometer readings into the pile's gravity on screen.
///
/// - Smooths the readings (a hand never holds still).
/// - Turns them by the screen's [rotation], so the pile falls the way the
///   world does: a phone held upside down (the screen not turned) pours its
///   tomatoes to the top of the screen; an iPad whose screen turned with it
///   keeps them at the bottom.
/// - A device lying flat pulls straight down the screen.
class TiltGravity {
  static const _smoothing = 0.2;
  static const _g = 9.81;

  /// The device counts as flat below this much gravity along the screen
  /// (in g), and tilted again above [_tiltedAbove], so it doesn't flicker.
  static const _flatBelow = 0.15, _tiltedAbove = 0.25;

  double _x = 0, _y = _g;
  bool _flat = false;
  int? _guess;

  /// The screen's rotation from [TiltSource.screenRotation]. While unknown
  /// it is guessed from how the screen is held.
  int? rotation;

  /// Gravity direction (unit vector, y down) for the latest [reading].
  Offset update((double, double, double) reading, {required bool landscape}) {
    final (ax, ay, _) = reading;
    _x += (ax - _x) * _smoothing;
    _y += (ay - _y) * _smoothing;
    return direction(_x / _g, _y / _g, landscape: landscape);
  }

  @visibleForTesting
  Offset direction(double ax, double ay, {required bool landscape}) {
    final g = onScreen(ax, ay, rotation ?? _guessRotation(ax, ay, landscape));
    final m = g.distance;
    _flat = m < (_flat ? _tiltedAbove : _flatBelow);
    return _flat ? const Offset(0, 1) : g / m;
  }

  /// The rotation the screen most likely has just turned to, from how the
  /// device is held: of the two that make it [landscape] (or portrait), the
  /// one that has the world's down most towards the bottom of the screen.
  /// For devices whose usual way up is portrait (see
  /// [TiltSource.rotationLags]).
  int rotationAfterTurn({required bool landscape}) {
    final ax = _x / _g, ay = _y / _g;
    final (a, b) = landscape ? (1, 3) : (0, 2);
    return onScreen(ax, ay, a).dy >= onScreen(ax, ay, b).dy ? a : b;
  }

  /// Gravity along the screen (y down) from readings in the device's axes.
  static Offset onScreen(double ax, double ay, int rotation) =>
      switch (rotation % 4) {
        0 => Offset(-ax, ay),
        1 => Offset(ay, ax),
        2 => Offset(ax, -ay),
        _ => Offset(-ay, -ax),
      };

  /// Without the real rotation: upright in portrait, and in landscape the
  /// side that was down when the screen turned.
  int _guessRotation(double ax, double ay, bool landscape) {
    if (!landscape) return _guess = 0;
    final current = _guess ?? 0;
    if (current == 1 || current == 3) {
      final other = 4 - current;
      // Only flip when the other side is clearly better.
      if (onScreen(ax, ay, other).dy > onScreen(ax, ay, current).dy + 0.9) {
        return _guess = other;
      }
      return current;
    }
    return _guess = onScreen(ax, ay, 1).dy >= onScreen(ax, ay, 3).dy ? 1 : 3;
  }
}
