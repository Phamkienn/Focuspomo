import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/clock.dart';
import '../../core/ids.dart';
import '../../data/kv_store.dart';
import '../../data/pomo_database.dart';
import '../../data/session_repository.dart';
import '../../domain/focus_session.dart';
import '../../domain/task.dart';
import '../../domain/timer_engine.dart';
import '../../services/timer_alerts.dart';
import '../tasks/tasks_controller.dart';

/// Runs the timer for the UI: applies [TimerEngine] steps, saves sessions and
/// the timer state in one transaction, keeps notifications in step, and
/// repaints once per second while a segment runs.
class TimerController extends ChangeNotifier with WidgetsBindingObserver {
  TimerController({
    required this._db,
    required this.tasks,
    required this._sessions,
    required this._kv,
    required this._alerts,
    required this._clock,
    required this._device,
    this._engine = const TimerEngine(),
  }) {
    _state = TimerState.fromJson(_kv.getJson(stateKey));
    if (_state.phase == TimerPhase.idle || tasks.byId(_state.taskId) == null) {
      _state = _engine.select(
        _state.phase == TimerPhase.idle ? _state : const TimerState(),
        _taskOrFirst(_state.taskId),
      );
    }
    tasks.addListener(_onTasksChanged);
    WidgetsBinding.instance.addObserver(this);
    // Catch up with time that passed while the app was closed.
    _apply(_engine.tick(_state, _clock.now()), live: false, force: true);
  }

  static const stateKey = 'timer.state';
  static const _askedKey = 'notify.asked';

  final TasksController tasks;
  final PomoDatabase _db;
  final SessionRepository _sessions;
  final KvStore _kv;
  final TimerAlerts _alerts;
  final Clock _clock;
  final String _device;
  final TimerEngine _engine;

  late TimerState _state;
  Timer? _ticker;
  String? _alertKey;
  bool _disposed = false;

  /// Bumped whenever a session is saved or changed (statistics listen).
  final ValueNotifier<int> sessionsVersion = ValueNotifier(0);

  TimerState get state => _state;

  /// The task the timer shows or runs.
  PomoTask get task => _taskOrFirst(_state.taskId);

  Duration get remaining => _state.remaining(_clock.now());

  /// The break that follows the cycle that just ended (on "Good job").
  RestKind? get nextRest => _engine.restAfter(_state, task);

  Duration restLength(RestKind kind) => TimerEngine.restLength(kind, task);

  // Actions ----------------------------------------------------------------

  void selectTask(PomoTask task) =>
      _apply(TimerStep(_engine.select(_state, task)));

  void start() {
    _apply(
      _engine.start(_state, task, _clock.now(), newSessionId: randomHex()),
    );
    unawaited(_askPermissionOnce());
  }

  /// Hold to stop finished. Returns false when the focus was too short to
  /// be saved.
  bool stopFocus() {
    final step = _engine.stopFocus(_state, _clock.now());
    _apply(step);
    return !step.events.any((e) => e is FocusDiscarded);
  }

  void extend() => _apply(_engine.extend(_state, _clock.now()));

  void startRest() => _apply(_engine.startRest(_state, task, _clock.now()));

  void skipRest() => _apply(
    _engine.skipRest(_state, task, _clock.now(), newSessionId: randomHex()),
  );

  void stopRest() => _apply(_engine.stopRest(_state));

  void finish() => _apply(_engine.finish(_state));

  // Internals --------------------------------------------------------------

  PomoTask _taskOrFirst(String? id) {
    final found = tasks.byId(id);
    return found != null && tasks.isActive(found.id) ? found : tasks.first;
  }

  void _apply(TimerStep step, {bool live = true, bool force = false}) {
    if (_disposed) return;
    if (!force && identical(step.state, _state) && step.events.isEmpty) return;

    var saved = false;
    _db.transaction(() {
      for (final event in step.events) {
        switch (event) {
          case FocusRecorded():
            _sessions.add(_sessionFrom(event));
            saved = true;
          case FocusExtended(
            :final sessionId,
            :final newEnd,
            :final addedSeconds,
          ):
            _sessions.extend(
              sessionId,
              newEnd: newEnd,
              addedSeconds: addedSeconds,
            );
            saved = true;
          case FocusDiscarded() || SegmentEnded():
            break;
        }
      }
      _kv.setJson(stateKey, step.state.toJson());
    });

    _state = step.state;
    if (saved) sessionsVersion.value++;
    if (live && step.events.any((e) => e is SegmentEnded)) _alerts.ring();
    _syncAlerts();
    _syncTicker();
    notifyListeners();
  }

  FocusSession _sessionFrom(FocusRecorded e) {
    final t = tasks.byId(e.taskId);
    return FocusSession(
      id: e.sessionId,
      taskId: e.taskId,
      taskName: t?.name ?? 'Task',
      taskColor: t?.colorValue ?? 0xFF9A918A,
      start: e.start,
      end: e.end,
      plannedSeconds: e.plannedSeconds,
      focusedSeconds: e.focusedSeconds,
      result: e.result,
      cycle: e.cycle,
      totalCycles: e.totalCycles,
      device: _device,
    );
  }

  /// Keeps the native countdown and alert in step with the running segment.
  void _syncAlerts() {
    final end = _state.segmentEnd;
    final running = _state.isRunning && end != null;
    final key = running
        ? '${_state.phase.name}@${end.millisecondsSinceEpoch}'
        : null;
    if (key == _alertKey) return;
    _alertKey = key;
    if (!running) {
      unawaited(_alerts.cancel());
      return;
    }
    final t = task;
    final cycle = '${_state.cycle}/${_state.totalCycles}';
    if (_state.phase == TimerPhase.focus) {
      final rest = _engine.restAfter(_state, t);
      unawaited(
        _alerts.schedule(
          end: end,
          runningTitle: _state.extending ? '${t.name} · thêm giờ' : t.name,
          runningText: 'Đang tập trung · cycle $cycle',
          doneTitle: 'Hết giờ tập trung',
          doneBody: switch (rest) {
            RestKind.short => '${t.name}: xong cycle $cycle. Nghỉ ngắn nhé.',
            RestKind.long => '${t.name}: xong cycle $cycle. Nghỉ dài nhé.',
            null => '${t.name}: xong cycle $cycle.',
          },
        ),
      );
    } else {
      final next = _state.isLastCycle
          ? 'Hết chuỗi cycle.'
          : 'Tiếp theo: cycle ${_state.cycle + 1}/${_state.totalCycles}.';
      unawaited(
        _alerts.schedule(
          end: end,
          runningTitle: _state.restKind == RestKind.long
              ? 'Nghỉ dài'
              : 'Nghỉ ngắn',
          runningText: '${t.name} · $next',
          doneTitle: 'Hết giờ nghỉ',
          doneBody: '${t.name} · $next',
        ),
      );
    }
  }

  /// Wakes up when the shown second changes, or when the segment ends.
  void _syncTicker() {
    _ticker?.cancel();
    _ticker = null;
    if (!_state.isRunning || _disposed) return;
    final micros = remaining.inMicroseconds % Duration.microsecondsPerSecond;
    final wait = micros == 0 ? Duration.microsecondsPerSecond : micros;
    _ticker = Timer(Duration(microseconds: wait + 2000), _onTick);
  }

  void _onTick() {
    final step = _engine.tick(_state, _clock.now());
    if (identical(step.state, _state)) {
      notifyListeners();
      _syncTicker();
    } else {
      _apply(step);
    }
  }

  void _onTasksChanged() {
    if (_state.phase == TimerPhase.idle) {
      _apply(TimerStep(_engine.select(_state, _taskOrFirst(_state.taskId))));
    } else {
      notifyListeners();
    }
  }

  Future<void> _askPermissionOnce() async {
    if (_kv.get(_askedKey) != null) return;
    _kv.set(_askedKey, '1');
    await _alerts.requestPermission();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _apply(_engine.tick(_state, _clock.now()), live: false);
      _syncTicker();
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    tasks.removeListener(_onTasksChanged);
    WidgetsBinding.instance.removeObserver(this);
    sessionsVersion.dispose();
    super.dispose();
  }
}
