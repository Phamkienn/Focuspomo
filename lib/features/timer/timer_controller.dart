import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/clock.dart';
import '../../core/ids.dart';
import '../../data/kv_store.dart';
import '../../data/pomo_database.dart';
import '../../data/session_repository.dart';
import '../../domain/focus_session.dart';
import '../../domain/session_run.dart';
import '../../domain/task.dart';
import '../../domain/timer_engine.dart';
import '../../services/timer_alerts.dart';
import '../tasks/tasks_controller.dart';
import 'timer_cues.dart';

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
    this._runListener,
  }) : _rules = rules ?? (() => const TimerRules()) {
    _state = TimerState.fromJson(_kv.getJson(stateKey));
    _run = SessionRun.fromJson(_kv.getJson(runKey));
    if (_run != null && _state.totalCycles != _run!.totalCycles) _run = null;
    if (_state.phase == TimerPhase.idle || tasks.byId(_state.taskId) == null) {
      if (_state.phase != TimerPhase.idle) _run = null;
      _state = _normalized(
        _engine.select(
          _state.phase == TimerPhase.idle ? _state : const TimerState(),
          _run == null ? _taskOrFirst(_state.taskId) : _runTask(_state.cycle),
        ),
      );
    }
    tasks.addListener(_onTasksChanged);
    WidgetsBinding.instance.addObserver(this);
    // Catch up with time that passed while the app was closed.
    _apply(_tick(), live: false, force: true);
  }

  static const stateKey = 'timer.state';

  /// The study session being run block by block (Notion "Hôm nay").
  static const runKey = 'timer.run';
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
  final RunListener? _runListener;

  late TimerState _state;
  SessionRun? _run;
  Timer? _ticker;
  String? _alertKey;
  bool _disposed = false;

  /// Whether the screen is being kept on (a focus or break runs).
  bool? _awake;

  /// Bumped whenever a session is saved or changed (statistics listen).
  final ValueNotifier<int> sessionsVersion = ValueNotifier(0);

  TimerState get state => _state;

  /// The task the timer shows or runs. In a study session: the running
  /// block's task, with the block's length.
  PomoTask get task =>
      _run == null ? _taskOrFirst(_state.taskId) : _runTask(_state.cycle);

  /// The study session being run, if any.
  SessionRun? get run => _run;

  /// Which block of [run] the timer is on.
  int get runIndex => _run?.indexAt(_state.cycle) ?? 0;

  /// No pausing now: a mock test (exam mode), on its own or in a session.
  bool get examMode =>
      _run == null ? task.examMode : _run!.blockAt(_state.cycle).exam;

  Duration get remaining => _state.remaining(_clock.now());

  /// Pausing for interruptions (Settings).
  TimerRules get rules => _rules();

  /// The running focus may pause now.
  bool get canPause => !examMode && _engine.canPause(_state, task, rules);

  /// Pauses left in this focus session.
  int get pausesLeft => (rules.maxPauses - _state.pauses).clamp(0, 99);

  /// Until a pause runs out by itself.
  Duration get pauseLeft => _state.pauseLeft(_clock.now());

  /// The break that follows the cycle that just ended (on "Good job").
  RestKind? get nextRest => _engine.restAfter(_state, task);

  Duration restLength(RestKind kind) => TimerEngine.restLength(kind, task);

  // Actions ----------------------------------------------------------------

  /// Shows [task] (idle only). Leaves a study session.
  void selectTask(PomoTask task) {
    if (_state.phase != TimerPhase.idle) return;
    final leaving = _run != null;
    _run = null;
    _apply(
      TimerStep(_engine.select(leaving ? const TimerState() : _state, task)),
      force: true,
    );
  }

  /// Starts a study session: its blocks run one after another, each with
  /// its own task and length. Only while idle.
  bool startRun(SessionRun run) {
    if (_state.phase != TimerPhase.idle) return false;
    _run = run;
    _state = TimerState.idleAt(
      taskId: run.blocks.first.taskId,
      cycle: 1,
      totalCycles: run.totalCycles,
    );
    _apply(
      _engine.start(_state, task, _clock.now(), newSessionId: randomHex()),
      started: run,
    );
    unawaited(_askPermissionOnce());
    return true;
  }

  /// Back to the plain task, out of the study session (idle only).
  void leaveRun() {
    if (_run == null || _state.phase != TimerPhase.idle) return;
    final last = _runTask(_state.cycle);
    _run = null;
    _apply(
      TimerStep(_engine.select(const TimerState(), _taskOrFirst(last.id))),
      force: true,
    );
  }

  /// The duration ruler: a new focus length for what Start will run (the
  /// task, or the session's block).
  void setFocusMinutes(int minutes) {
    if (_state.phase != TimerPhase.idle) return;
    final run = _run;
    if (run == null) {
      tasks.save(task.copyWith(focusMinutes: minutes));
      return;
    }
    _run = run.withFocus(run.indexAt(_state.cycle), minutes);
    _apply(TimerStep(_state), force: true);
  }

  void start() {
    _apply(
      _engine.start(_state, task, _clock.now(), newSessionId: randomHex()),
    );
    unawaited(_askPermissionOnce());
  }

  /// An interruption: the countdown stands still for a while.
  void pause() {
    if (examMode) return;
    _apply(_engine.pause(_state, task, rules, _clock.now()));
  }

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
    _engine.skipRest(
      _state,
      task,
      _clock.now(),
      newSessionId: randomHex(),
      next: _run == null ? null : _runTask(_state.cycle + 1),
    ),
  );

  void stopRest() => _apply(_engine.stopRest(_state));

  /// Ends the chain here (and the study session with it).
  void finish() {
    final step = _engine.finish(_state);
    if (step.state.phase == TimerPhase.idle && _run != null) {
      final last = _runTask(_state.cycle);
      _run = null;
      _apply(
        TimerStep(_engine.select(const TimerState(), _taskOrFirst(last.id))),
        force: true,
      );
      return;
    }
    _apply(step);
  }

  // Internals --------------------------------------------------------------

  PomoTask _taskOrFirst(String? id) {
    final found = tasks.byId(id);
    return found != null && tasks.isActive(found.id) ? found : tasks.first;
  }

  /// The task of cycle [cycle] of the study session.
  PomoTask _runTask(int cycle) {
    final run = _run!;
    final base = tasks.byId(run.blockAt(cycle).taskId) ?? tasks.first;
    return run.taskAt(cycle, base);
  }

  /// In a study session, idle shows the next cycle's block (so Start runs
  /// it, and the right task is shown).
  TimerState _normalized(TimerState s) {
    if (_run == null || s.phase != TimerPhase.idle) return s;
    final id = _runTask(s.cycle).id;
    return s.taskId == id ? s : s.copyWith(taskId: id);
  }

  void _apply(
    TimerStep step, {
    bool live = true,
    bool force = false,
    SessionRun? started,
  }) {
    if (_disposed) return;
    if (!force && identical(step.state, _state) && step.events.isEmpty) return;

    final run = _run;
    // The session is over once its chain is back to the start (the last
    // block done, or "finish"); a hold-to-stop keeps it.
    final over =
        run != null &&
        step.state.phase == TimerPhase.idle &&
        step.state.cycle == 1 &&
        (_state.phase == TimerPhase.focusDone ||
            _state.phase == TimerPhase.rest);
    var next = step.state;
    if (over) {
      _run = null;
      next = _engine.select(
        next,
        _taskOrFirst(run.blockAt(_state.cycle).taskId),
      );
    } else {
      next = _normalized(next);
    }

    var saved = false;
    _db.transaction(() {
      if (started != null) _runListener?.runStarted(started);
      for (final event in step.events) {
        switch (event) {
          case FocusRecorded():
            _sessions.add(_sessionFrom(event));
            saved = true;
            if (run != null && event.result == SessionResult.completed) {
              final index = run.indexAt(event.cycle);
              if (event.cycle == run.lastCycleOf(index)) {
                _runListener?.blockDone(run, index);
              }
            }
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
      _kv.setJson(stateKey, next.toJson());
      final current = _run;
      if (current == null) {
        _kv.remove(runKey);
      } else {
        _kv.setJson(runKey, current.toJson());
      }
    });

    final before = _state;
    _state = next;
    if (saved) sessionsVersion.value++;
    if (live) {
      final cue = timerCue(before, next, step.events);
      if (cue != null) _alerts.cue(cue);
    }
    final awake = next.isRunning;
    if (awake != _awake) {
      _awake = awake;
      _alerts.keepScreenOn(awake);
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
    // No task names: these show on the lock screen (and iPad's Live
    // Activity), where anyone near the device can read them.
    final t = task;
    final cycle = '${_state.cycle}/${_state.totalCycles}';
    if (_state.phase == TimerPhase.focus) {
      final rest = _engine.restAfter(_state, t);
      final auto = rules.autoContinue;
      final title = _state.extending
          ? 'Đang tập trung · thêm giờ'
          : 'Đang tập trung';
      final text = 'Cycle $cycle';
      unawaited(
        _alerts.schedule(
          end: end,
          runningTitle: paused ? 'Tạm dừng' : title,
          runningText: paused
              ? 'Tự chạy tiếp lúc ${_clockTime(until)} · cycle $cycle'
              : text,
          doneTitle: 'Hết giờ tập trung',
          doneBody: switch (rest) {
            RestKind.short when auto => 'Xong cycle $cycle. Đang nghỉ ngắn.',
            RestKind.long when auto => 'Xong cycle $cycle. Đang nghỉ dài.',
            RestKind.short => 'Xong cycle $cycle. Nghỉ ngắn nhé.',
            RestKind.long => 'Xong cycle $cycle. Nghỉ dài nhé.',
            null => 'Xong cycle $cycle.',
          },
          pause: paused
              ? PauseAlert(
                  until: until,
                  title: 'Hết giờ tạm dừng',
                  body: 'Đồng hồ đã chạy tiếp.',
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
          runningText: next,
          doneTitle: 'Hết giờ nghỉ',
          doneBody: rules.autoContinue && !_state.isLastCycle
              ? 'Cycle ${_state.cycle + 1}/${_state.totalCycles} đã bắt đầu.'
              : next,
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
        ? AutoContinue(
            task: task,
            newSessionId: randomHex,
            taskFor: _run == null ? null : _runTask,
          )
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
      _apply(TimerStep(_engine.select(_state, task)));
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
    if (_awake ?? false) _alerts.keepScreenOn(false);
    _ticker?.cancel();
    tasks.removeListener(_onTasksChanged);
    WidgetsBinding.instance.removeObserver(this);
    sessionsVersion.dispose();
    super.dispose();
  }
}
