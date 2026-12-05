import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/block_list.dart';
import 'app_blocker.dart';
import 'win32_windows_api.dart';

/// The window in front, as far as the blocker needs to know it.
@immutable
class FrontWindow {
  const FrontWindow({
    required this.handle,
    required this.exe,
    required this.title,
    this.own = false,
  });

  /// The window's handle, to minimize it.
  final int handle;

  /// Its program's file name in lower case (`chrome.exe`), or empty when
  /// Windows would not say (some system windows).
  final String exe;

  /// The window title, e.g. the browser tab's name.
  final String title;

  /// One of Pomo's own windows.
  final bool own;
}

/// The few Windows calls the blocker makes. Only the program's file name
/// and the window title are read; never what is inside a window.
abstract interface class WindowsApi {
  /// The window the user is looking at, or null.
  FrontWindow? front();

  /// Programs with a window open now, one entry per program.
  List<PickableApp> openPrograms();

  /// Sends [handle]'s window to the taskbar.
  void minimize(int handle);

  /// Brings Pomo's window forward.
  void showPomo();
}

/// Why [window] is blocked by [session]: the program's name or the title
/// word found, or null when it may stay.
String? blockedBy(BlockSession session, FrontWindow window) {
  if (window.own || BlockList.windowsAlwaysAllowed.contains(window.exe)) {
    return null;
  }
  if (window.exe.isNotEmpty && session.ids.contains(window.exe)) {
    return BlockList.exeLabel(window.exe);
  }
  final title = window.title.toLowerCase();
  if (title.isEmpty) return null;
  for (final word in session.keywords) {
    if (title.contains(word.toLowerCase())) return word;
  }
  return null;
}

/// Windows: while a session blocks, looks at the window in front a few
/// times a second; a blocked one goes to the taskbar and Pomo comes
/// forward with a short notice. Nothing runs when nothing is blocked, and
/// nothing goes on after the app is closed.
class WindowsAppBlocker implements AppBlocker {
  WindowsAppBlocker({
    WindowsApi? api,
    DateTime Function()? now,
    this.interval = const Duration(milliseconds: 700),
  }) : _api = api ?? Win32WindowsApi(),
       _now = now ?? DateTime.now;

  final WindowsApi _api;
  final DateTime Function() _now;
  final Duration interval;

  final _blocked = StreamController<String>.broadcast();
  BlockSession? _session;
  Timer? _watch;

  /// The last window sent away and when, so one stubborn window gives one
  /// notice, not one every check.
  int? _lastHandle;
  DateTime? _lastAt;

  @override
  BlockerPlatform get platform => BlockerPlatform.windows;

  @override
  Future<BlockerStatus> status() async =>
      const BlockerStatus(allowed: true, running: true);

  @override
  Future<List<PickableApp>> apps() async {
    try {
      return _api.openPrograms()..sort(
        (a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()),
      );
    } on Object {
      return const [];
    }
  }

  @override
  Future<void> apply(BlockSession? session) async {
    _session = session;
    _watch?.cancel();
    _watch = null;
    if (session == null) return;
    _watch = Timer.periodic(interval, (_) => check());
    check();
  }

  /// One look at the window in front (on the timer; tests call it).
  @visibleForTesting
  void check() {
    final session = _session;
    if (session == null) return;
    final now = _now();
    if (!now.isBefore(session.until)) {
      // The focus ran out while nobody told us (e.g. the app was asleep).
      unawaited(apply(null));
      return;
    }
    final FrontWindow? window;
    try {
      window = _api.front();
    } on Object {
      return;
    }
    if (window == null) return;
    final reason = blockedBy(session, window);
    if (reason == null) return;
    try {
      _api.minimize(window.handle);
      _api.showPomo();
    } on Object {
      // A window of a program run as administrator cannot be touched.
    }
    final repeat =
        _lastHandle == window.handle &&
        _lastAt != null &&
        now.difference(_lastAt!) < const Duration(seconds: 3);
    _lastHandle = window.handle;
    _lastAt = now;
    if (!repeat) _blocked.add(reason);
  }

  @override
  Future<void> openAccessibilitySettings() async {}

  @override
  Future<void> openAppInfo() async {}

  @override
  Stream<String> get blocked => _blocked.stream;

  @override
  void dispose() {
    _watch?.cancel();
    _watch = null;
    _session = null;
    unawaited(_blocked.close());
  }
}
