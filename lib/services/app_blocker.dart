import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/block_list.dart';
import 'windows_blocker.dart';

/// Where blocking works: Samsung (Android), Windows, or nowhere (iPad).
enum BlockerPlatform { android, windows, none }

/// Whether this device's blocker can work now.
@immutable
class BlockerStatus {
  const BlockerStatus({
    this.allowed = false,
    this.running = false,
    this.restricted = false,
  });

  /// Android: the accessibility service is switched on. Windows: always.
  final bool allowed;

  /// The service is connected and will see the next app (Android).
  final bool running;

  /// Android 13+: an app installed outside the Play Store must first get
  /// "Allow restricted settings" before its accessibility service can be
  /// switched on.
  final bool restricted;

  bool get ready => allowed && running;

  @override
  bool operator ==(Object other) =>
      other is BlockerStatus &&
      other.allowed == allowed &&
      other.running == running &&
      other.restricted == restricted;

  @override
  int get hashCode => Object.hash(allowed, running, restricted);
}

/// An app the user can put on the block list: installed (Android) or with
/// a window open now (Windows).
@immutable
class PickableApp {
  const PickableApp({
    required this.id,
    required this.label,
    this.icon,
    this.alwaysAllowed = false,
  });

  final String id;
  final String label;

  /// PNG bytes (Android).
  final Uint8List? icon;

  /// Phone, messages, the home screen, settings, the keyboard and Pomo
  /// itself are never blocked.
  final bool alwaysAllowed;
}

/// The device's way of keeping distracting apps away during a focus.
abstract interface class AppBlocker {
  BlockerPlatform get platform;

  Future<BlockerStatus> status();

  /// Apps to choose from, by name.
  Future<List<PickableApp>> apps();

  /// Blocks [session]'s apps until its end, or nothing when null. Android
  /// keeps blocking after the app is closed, up to [BlockSession.until].
  Future<void> apply(BlockSession? session);

  /// Android: the system's accessibility list, or Pomo's app info page
  /// (where "Allow restricted settings" lives).
  Future<void> openAccessibilitySettings();
  Future<void> openAppInfo();

  /// The name of something just blocked (Windows; Android shows its own
  /// block screen).
  Stream<String> get blocked;

  void dispose();

  /// The blocker of the device the app runs on.
  static AppBlocker forThisDevice() {
    if (kIsWeb) return const NoAppBlocker();
    if (Platform.isAndroid) return AndroidAppBlocker();
    if (Platform.isWindows) return WindowsAppBlocker();
    return const NoAppBlocker();
  }
}

/// iPad (and anything else): apps cannot be blocked.
class NoAppBlocker implements AppBlocker {
  const NoAppBlocker();

  @override
  BlockerPlatform get platform => BlockerPlatform.none;

  @override
  Future<BlockerStatus> status() async => const BlockerStatus();

  @override
  Future<List<PickableApp>> apps() async => const [];

  @override
  Future<void> apply(BlockSession? session) async {}

  @override
  Future<void> openAccessibilitySettings() async {}

  @override
  Future<void> openAppInfo() async {}

  @override
  Stream<String> get blocked => const Stream.empty();

  @override
  void dispose() {}
}

/// Samsung: an accessibility service that only learns which app comes to
/// the front (never what is on screen) and covers a blocked app with
/// Pomo's block screen. See PomoBlockerService.kt.
class AndroidAppBlocker implements AppBlocker {
  AndroidAppBlocker();

  static const _channel = MethodChannel('pomo/blocker');

  @override
  BlockerPlatform get platform => BlockerPlatform.android;

  @override
  Future<BlockerStatus> status() async {
    try {
      final map = await _channel.invokeMapMethod<String, Object?>('status');
      return BlockerStatus(
        allowed: map?['allowed'] == true,
        running: map?['running'] == true,
        restricted: map?['restricted'] == true,
      );
    } on PlatformException {
      return const BlockerStatus();
    } on MissingPluginException {
      return const BlockerStatus();
    }
  }

  @override
  Future<List<PickableApp>> apps() async {
    try {
      final list = await _channel.invokeListMethod<Object?>('apps') ?? [];
      return [
        for (final item in list)
          if (item is Map)
            PickableApp(
              id: item['id'] as String,
              label: item['label'] as String,
              icon: item['icon'] as Uint8List?,
              alwaysAllowed: item['allowed'] == true,
            ),
      ]..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }

  @override
  Future<void> apply(BlockSession? session) => _call(
    session == null ? 'clear' : 'apply',
    session == null
        ? null
        : {
            'untilMs': session.until.millisecondsSinceEpoch,
            'endsAtMs': session.endsAt?.millisecondsSinceEpoch,
            'title': session.title,
            'paused': session.paused,
            'ids': session.ids.toList(),
          },
  );

  @override
  Future<void> openAccessibilitySettings() => _call('openAccessibility');

  @override
  Future<void> openAppInfo() => _call('openAppInfo');

  Future<void> _call(String method, [Object? args]) async {
    try {
      await _channel.invokeMethod<void>(method, args);
    } on PlatformException {
      // Nothing more the app can do; the status shows what is missing.
    } on MissingPluginException {
      // Tests and other hosts.
    }
  }

  @override
  Stream<String> get blocked => const Stream.empty();

  @override
  void dispose() {}
}
