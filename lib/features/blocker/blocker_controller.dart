import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/clock.dart';
import '../../data/kv_store.dart';
import '../../domain/block_list.dart';
import '../../services/app_blocker.dart';
import '../settings/settings_controller.dart';
import '../timer/timer_controller.dart';

/// Keeps the device's blocker in step with the timer: the task's block
/// list is blocked during its focus (and breaks, if chosen), and nothing
/// otherwise.
class BlockerController extends ChangeNotifier with WidgetsBindingObserver {
  BlockerController({
    required this._blocker,
    required KvStore kv,
    required this._timer,
    required this._settings,
    required this._clock,
  }) : _kv = kv,
       _list = BlockList.fromJson(kv.getJson(listKey)) {
    _timer.addListener(_sync);
    _settings.addListener(_sync);
    _blockedEvents = _blocker.blocked.listen(_onBlocked);
    WidgetsBinding.instance.addObserver(this);
    // Hand the platform the current state (it may have been cleared).
    _sync(force: true);
    unawaited(refreshStatus());
  }

  static const listKey = 'blocker.list';

  /// Strict mode: how long to hold to stop while blocking.
  static const strictHold = Duration(seconds: 10);

  final AppBlocker _blocker;
  final KvStore _kv;
  final TimerController _timer;
  final SettingsController _settings;
  final Clock _clock;
  StreamSubscription<String>? _blockedEvents;
  bool _disposed = false;

  BlockerPlatform get platform => _blocker.platform;

  /// Samsung and Windows; not iPad.
  bool get supported => platform != BlockerPlatform.none;

  BlockList _list;
  BlockList get list => _list;

  BlockerStatus _status = const BlockerStatus();
  BlockerStatus get status => _status;

  BlockSession? _applied;

  /// What is blocked now, or null.
  BlockSession? get session => _applied;

  /// Strict mode while blocking: a long hold to stop, no list changes.
  bool get strictNow => _settings.value.strictBlock && _applied != null;

  /// The last thing blocked (Windows), for a short notice in the app.
  final lastBlocked = ValueNotifier<String?>(null);

  /// Saves the block list. Refused while strict mode is blocking.
  bool setList(BlockList next) {
    if (strictNow || next == _list) return !strictNow;
    _list = next;
    _kv.setJson(listKey, next.toJson());
    _sync();
    notifyListeners();
    return true;
  }

  Future<List<PickableApp>> apps() => _blocker.apps();

  Future<void> refreshStatus() async {
    final next = await _blocker.status();
    if (_disposed || next == _status) return;
    _status = next;
    notifyListeners();
  }

  Future<void> openAccessibilitySettings() =>
      _blocker.openAccessibilitySettings();

  Future<void> openAppInfo() => _blocker.openAppInfo();

  void _sync({bool force = false}) {
    if (_disposed) return;
    final desired = blockSessionFor(
      state: _timer.state,
      task: _timer.task,
      list: _list,
      blockInBreaks: _settings.value.blockInBreaks,
      now: _clock.now(),
    );
    if (!force && desired == _applied) return;
    final changed = desired != _applied;
    _applied = desired;
    unawaited(_blocker.apply(desired));
    if (changed) notifyListeners();
  }

  void _onBlocked(String name) => lastBlocked.value = name;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from the system's settings: the service may be on now.
    if (state == AppLifecycleState.resumed) unawaited(refreshStatus());
  }

  /// Stops listening. Blocking itself goes on (Android) until the session
  /// ends, as it should when the app is closed.
  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _timer.removeListener(_sync);
    _settings.removeListener(_sync);
    unawaited(_blockedEvents?.cancel());
    _blocker.dispose();
    lastBlocked.dispose();
    super.dispose();
  }
}
