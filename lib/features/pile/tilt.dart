import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:sensors_plus/sensors_plus.dart';

/// Where accelerometer readings come from (a fake in tests).
abstract interface class TiltSource {
  /// Readings in m/s², Android axes: x right, y up, z out of the screen;
  /// a phone standing upright reads about (0, 9.8, 0). Empty when the
  /// device has no sensor.
  Stream<(double, double, double)> readings();
}

/// No sensor (Windows, tests): the pile falls straight down.
class NoTilt implements TiltSource {
  const NoTilt();

  @override
  Stream<(double, double, double)> readings() => const Stream.empty();
}

/// The phone or tablet accelerometer (Android and iOS; no permission needed).
class SensorTilt implements TiltSource {
  const SensorTilt();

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
}

/// Turns raw accelerometer readings into the pile's gravity on screen.
///
/// - Smooths the readings (a hand never holds still).
/// - Finds how the UI is turned against the device: of the two turns that
///   match the screen's orientation, the one where gravity points most
///   "down" (the OS rotated the UI so that down is down).
/// - A device lying flat pulls straight down, and tomatoes never fall up
///   over the timer.
class TiltGravity {
  static const _smoothing = 0.2;
  static const _g = 9.81;

  double _x = 0, _y = _g;
  int? _turns;

  /// Gravity direction (unit vector, y down) for the latest [reading].
  Offset update((double, double, double) reading, {required bool landscape}) {
    final (ax, ay, _) = reading;
    _x += (ax - _x) * _smoothing;
    _y += (ay - _y) * _smoothing;
    return direction(_x / _g, _y / _g, landscape: landscape);
  }

  @visibleForTesting
  Offset direction(double ax, double ay, {required bool landscape}) {
    // In the device's own (portrait) frame, on screen axes.
    final g = Offset(-ax, ay);
    final options = landscape ? const [1, 3] : const [0, 2];
    var turns = _turns;
    if (turns == null || !options.contains(turns)) {
      turns = options.reduce(
        (a, b) => _rotate(g, a).dy >= _rotate(g, b).dy ? a : b,
      );
    } else {
      // Only flip when the other turn is clearly better (upside down).
      final other = options.firstWhere((t) => t != turns);
      if (_rotate(g, other).dy > _rotate(g, turns).dy + 0.9) turns = other;
    }
    _turns = turns;
    return gravityFrom(_rotate(g, turns));
  }

  /// [g] in units of 9.81 m/s², on screen axes.
  static Offset gravityFrom(Offset g) {
    const down = Offset(0, 1);
    final m = g.distance;
    if (m < 0.15) return down;
    final w = _smoothstep(0.15, 0.45, m);
    var dir = Offset.lerp(down, g / m, w)!;
    dir = dir / dir.distance;
    if (dir.dy < 0.2) {
      // Sideways at most: keep a little "down" so nothing climbs the wall.
      final x = math.sqrt(1 - 0.04) * (dir.dx >= 0 ? 1 : -1);
      dir = Offset(x, 0.2);
    }
    return dir;
  }

  static Offset _rotate(Offset v, int quarterTurns) => switch (quarterTurns) {
    0 => v,
    1 => Offset(-v.dy, v.dx),
    2 => Offset(-v.dx, -v.dy),
    _ => Offset(v.dy, -v.dx),
  };

  static double _smoothstep(double a, double b, double x) {
    final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }
}
