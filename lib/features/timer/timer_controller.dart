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
    TimerRules Function()? rules,
    this._engine = const TimerEngine(),
  }) : _rules = rules ?? (() => const TimerRules()) {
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
    _apply(_tick(), live: false, force: true);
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
  final TimerRules Function() _rules;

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

  /// Pausing for interruptions (Settings).
  TimerRules get rules => _rules();

  /// The running focus may pause now.
  bool get canPause => _engine.canPause(_state, task, rules);

  /// Pauses left in this focus session.
  int get pausesLeft => (rules.maxPauses - _state.pauses).clamp(0, 99);

  /// Until a pause runs out by itself.
  Duration get pauseLeft => _state.pauseLeft(_clock.now());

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

  /// An interruption: the countdown stands still for a while.
  void pause() => _apply(_engine.pause(_state, task, rules, _clock.now()));

  void resume() => _apply(_engine.resume(_state, _clock.now()));

  /// The pause or auto-continue settings changed: refresh what the
  /// notification says and whether pausing is allowed.
  void rulesChanged() {
    if (_disposed) return;
    _syncAlerts();
    notifyListeners();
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
            :final pauses,
            :final pausedSeconds,
          ):
            _sessions.extend(
              sessionId,
              newEnd: newEnd,
              addedSeconds: addedSeconds,
              pauses: pauses,
              pausedSeconds: pausedSeconds,
            );
            saved = true;
          case FocusDiscarded() || SegmentEnded() || PauseEnded():
            break;
        }
      }
      _kv.setJson(stateKey, step.state.toJson());
    });

    _state = step.state;
    if (saved) sessionsVersion.value++;
    if (live && step.events.any((e) => e is SegmentEnded || e is PauseEnded)) {
      _alerts.ring();
    }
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
      pauses: e.pauses,
      pausedSeconds: e.pausedSeconds,
    );
  }

  /// Keeps the native countdown and alert in step with the running segment.
  void _syncAlerts() {
    final until = _state.pauseUntil;
    final paused = _state.isPaused && until != null;
    // Paused: the end if the focus runs on by itself when the pause is over.
    final end = paused
        ? until.add(_state.remaining(_clock.now()))
        : _state.segmentEnd;
    final running = _state.isRunning && end != null;
    final key = running
        ? '${_state.phase.name}@${end.millisecondsSinceEpoch}'
              '${paused ? ' paused' : ''}${rules.autoContinue ? ' auto' : ''}'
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
      final auto = rules.autoContinue;
      final title = _state.extending ? '${t.name} · thêm giờ' : t.name;
      final text = 'Đang tập trung · cycle $cycle';
      unawaited(
        _alerts.schedule(
          end: end,
          runningTitle: paused ? '$title · tạm dừng' : title,
          runningText: paused
              ? 'Tự chạy tiếp lúc ${_clockTime(until)} · cycle $cycle'
              : text,
          doneTitle: 'Hết giờ tập trung',
          doneBody: switch (rest) {
            RestKind.short when auto =>
              '${t.name}: xong cycle $cycle. Đang nghỉ ngắn.',
            RestKind.long when auto =>
              '${t.name}: xong cycle $cycle. Đang nghỉ dài.',
            RestKind.short => '${t.name}: xong cycle $cycle. Nghỉ ngắn nhé.',
            RestKind.long => '${t.name}: xong cycle $cycle. Nghỉ dài nhé.',
            null => '${t.name}: xong cycle $cycle.',
          },
          pause: paused
              ? PauseAlert(
                  until: until,
                  title: 'Hết giờ tạm dừng',
                  body: '${t.name}: đồng hồ đã chạy tiếp.',
                  runningTitle: title,
                  runningText: text,
                )
              : null,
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
          doneBody: rules.autoContinue && !_state.isLastCycle
              ? '${t.name} · cycle ${_state.cycle + 1}/${_state.totalCycles} '
                    'đã bắt đầu.'
              : '${t.name} · $next',
        ),
      );
    }
  }

  static String _clockTime(DateTime t) {
    final local = t.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.hour)}:${two(local.minute)}';
  }

  /// [TimerEngine.tick] with the auto-continue setting.
  TimerStep _tick() => _engine.tick(
    _state,
    _clock.now(),
    auto: rules.autoContinue
        ? AutoContinue(task: task, newSessionId: randomHex)
        : null,
  );

  /// Wakes up when the shown second changes, or when the segment (or a
  /// pause) ends.
  void _syncTicker() {
    _ticker?.cancel();
    _ticker = null;
    if (!_state.isRunning || _disposed) return;
    final left = _state.isPaused ? pauseLeft : remaining;
    final micros = left.inMicroseconds % Duration.microsecondsPerSecond;
    final wait = micros == 0 ? Duration.microsecondsPerSecond : micros;
    _ticker = Timer(Duration(microseconds: wait + 2000), _onTick);
  }

  void _onTick() {
    final step = _tick();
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
      _apply(_tick(), live: false);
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
