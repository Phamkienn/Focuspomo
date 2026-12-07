import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../domain/session_run.dart';
import '../../domain/task.dart';
import '../../domain/timer_engine.dart';
import '../blocker/blocker_controller.dart';
import '../notion/today_sheet.dart';
import '../../theme/pomo_theme.dart';
import '../../widgets/round_icon_button.dart';
import '../pile/tilt.dart';
import '../pile/week_pile.dart';
import '../settings/settings_controller.dart';
import '../tasks/task_picker_sheet.dart';
import 'clock_text.dart';
import 'cycle_dots.dart';
import 'duration_ruler.dart';
import 'hold_to_stop.dart';
import 'rolling_clock.dart';
import 'timer_controller.dart';
import 'tomato_mascot.dart';

/// The home screen: idle → focus → "good job" → break → idle.
///
/// One layout that moves between the phases:
/// - Start: the digits glide down to the middle and shrink a little, the
///   task and the button fade away, and the tomato pile drops off the
///   bottom of the screen.
/// - Time's up: the digits dim, then the "good job" card zooms in as they
///   fade out.
/// - Break: the card fades away and the break countdown fades in.
/// - Back to idle: everything returns, the pile rises, and the new tomato
///   drops onto it.
/// - Tap the digits (idle): a ruler under them sets the task's focus length.
class TimerScreen extends StatefulWidget {
  const TimerScreen({
    super.key,
    this.visible = true,
    this.tilt,
    this.onSettings,
    this.onCalendar,
    this.onSummary,
    this.onAdjusting,
  });

  /// False while another page covers the timer: the pile rests.
  final bool visible;

  /// Accelerometer for the pile (the device's own when null).
  final TiltSource? tilt;

  final VoidCallback? onSettings;
  final VoidCallback? onCalendar;
  final VoidCallback? onSummary;

  /// The duration ruler opened (true) or closed (false).
  final ValueChanged<bool>? onAdjusting;

  @override
  State<TimerScreen> createState() => _TimerScreenState();
}

class _TimerScreenState extends State<TimerScreen>
    with TickerProviderStateMixin {
  /// 0 = idle layout, 1 = running layout (focus, good job, break).
  late final AnimationController _run = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  /// The "good job" card: the digits dim first, then the card comes in.
  late final AnimationController _done = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 750),
    reverseDuration: const Duration(milliseconds: 450),
  );

  /// The duration ruler: 0 = closed, 1 = open.
  late final AnimationController _ruler = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );

  late final TiltSource _deviceTilt = widget.tilt ?? SensorTilt.forThisDevice();

  /// The ruler is open, set to [_draft] minutes.
  bool _adjusting = false;
  int _draft = 25;

  TimerController? _timer;
  BlockerController? _blocker;
  TimerPhase _phase = TimerPhase.idle;

  /// Focus or break: what the running layout shows, also while it leaves.
  TimerPhase _running = TimerPhase.focus;
  bool _roll = false;

  /// The card as it was when time was up, kept while it fades away.
  Widget? _doneCard;
  Widget? _topBar;
  bool? _topBarToday;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final services = AppScope.of(context);
    if (!identical(services.blocker, _blocker)) {
      _blocker?.lastBlocked.removeListener(_onBlocked);
      _blocker = services.blocker..lastBlocked.addListener(_onBlocked);
    }
    final timer = services.timer;
    if (identical(timer, _timer)) return;
    _timer?.removeListener(_onTimer);
    _timer = timer..addListener(_onTimer);
    _setPhase(timer.state.phase);
    // Open in the right layout, without animating.
    _run.value = _phase == TimerPhase.idle ? 0 : 1;
    _done.value = _phase == TimerPhase.focusDone ? 1 : 0;
  }

  @override
  void dispose() {
    _timer?.removeListener(_onTimer);
    _blocker?.lastBlocked.removeListener(_onBlocked);
    _run.dispose();
    _done.dispose();
    _ruler.dispose();
    super.dispose();
  }

  void _openRuler() {
    if (_adjusting || _phase != TimerPhase.idle) return;
    setState(() {
      _adjusting = true;
      _draft = _timer!.task.focusMinutes;
      _roll = false;
    });
    _ruler.forward();
    widget.onAdjusting?.call(true);
  }

  /// Keeps the new length for the task (or the session's block).
  void _closeRuler() {
    if (!_adjusting) return;
    final timer = _timer!;
    if (_draft != timer.task.focusMinutes) timer.setFocusMinutes(_draft);
    setState(() => _adjusting = false);
    _ruler.reverse();
    widget.onAdjusting?.call(false);
  }

  void _setPhase(TimerPhase phase) {
    _phase = phase;
    if (phase == TimerPhase.focus || phase == TimerPhase.rest) {
      _running = phase;
    }
  }

  void _onTimer() {
    final state = _timer!.state;
    final changed = state.phase != _phase;
    setState(() {
      // Countdown ticks change in place; a new task or phase rolls.
      _roll = changed || !state.isRunning;
      _setPhase(state.phase);
    });
    if (!changed) return;
    if (_phase == TimerPhase.idle) {
      _run.reverse();
    } else {
      _run.forward();
    }
    if (_phase == TimerPhase.focusDone) {
      _done.forward();
    } else {
      _done.reverse();
    }
  }

  void _start(AppSettings settings) {
    if (settings.haptics) HapticFeedback.mediumImpact();
    final timer = _timer!;
    timer.start();
    // iPad cannot block apps: its own Focus mode can.
    if (!_blocker!.supported &&
        settings.focusReminder &&
        timer.task.blockApps &&
        timer.state.phase == TimerPhase.focus) {
      _snack(
        'Nhớ bật Tập trung (Focus) của iPad để chặn thông báo và app',
        action: SnackBarAction(
          label: 'Không nhắc nữa',
          onPressed: () =>
              AppScope.of(context).settings
                  .update((s) => s.copyWith(focusReminder: false)),
        ),
      );
    }
  }

  /// Windows: a blocked program was just closed to the taskbar.
  void _onBlocked() {
    final blocker = _blocker!;
    final name = blocker.lastBlocked.value;
    if (name == null || !mounted) return;
    blocker.lastBlocked.value = null;
    _snack('Đã chặn $name · quay lại tập trung nhé');
  }

  void _snack(String text, {SnackBarAction? action}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), action: action));
  }

  void _pause(AppSettings settings) {
    if (settings.haptics) HapticFeedback.selectionClick();
    _timer!.pause();
  }

  void _resume(AppSettings settings) {
    if (settings.haptics) HapticFeedback.mediumImpact();
    _timer!.resume();
  }

  void _stopFocus() {
    final saved = _timer!.stopFocus();
    if (!saved) _snack('Chưa đủ 1 phút nên không lưu');
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        services.settings,
        services.blocker,
        services.notion,
      ]),
      builder: (context, _) {
        final settings = services.settings.value;
        return PopScope(
          canPop: !_adjusting,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _closeRuler();
          },
          child: Scaffold(
            body: _Background(
              phase: _phase,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _PileLayer(
                    run: _run,
                    child: WeekPile(
                      active: _phase == TimerPhase.idle && widget.visible,
                      tilt: settings.tilt ? _deviceTilt : const NoTilt(),
                      haptics: settings.haptics,
                      firstWeekday: settings.firstWeekday,
                      dayStartHour: settings.dayStartHour,
                    ),
                  ),
                  // The pile steps back behind a plain background while the
                  // ruler is open; a tap on it closes the ruler.
                  AnimatedBuilder(
                    animation: _ruler,
                    builder: (context, _) {
                      final t = Curves.easeOut.transform(_ruler.value);
                      if (t == 0) return const SizedBox.shrink();
                      final c = context.pomo;
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _adjusting ? _closeRuler : null,
                        child: ColoredBox(
                          color: Color.lerp(
                            c.bgTop,
                            c.bgBottom,
                            0.5,
                          )!.withValues(alpha: 0.9 * t),
                        ),
                      );
                    },
                  ),
                  _CenteredSafeArea(
                    child: LayoutBuilder(
                      builder: (context, box) =>
                          _stage(context, box.biggest, settings),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _stage(BuildContext context, Size size, AppSettings settings) {
    final timer = _timer!;
    final m = StageMetrics.of(size);
    // Everything but the digits.
    final s = m.ui;
    final digitsHeight = m.digitsHeight;
    final idleY = m.idleY;
    final runY = m.runY;
    final startY = m.startY;
    // On its side the screen has little height to spare. The buttons go
    // in one row near the bottom (while running, above the hold band), and
    // the details get what is left under the digits, shrunk if they must.
    final landscape = m.landscape;
    final rowHeight = math.max(56 * s, 48.0);
    final idleRowTop = size.height - 16 * s - rowHeight;
    final runRowTop =
        size.height - HoldToStop.bandHeight(context, s) - 4 * s - rowHeight;

    final state = timer.state;
    final idle = _phase == TimerPhase.idle && !_adjusting;
    final focusing = _phase == TimerPhase.focus;
    final paused = focusing && state.isPaused;
    final rules = timer.rules;
    // No pause button in exam mode or with pausing turned off.
    final pausing =
        !timer.examMode && rules.maxPauses > 0 && rules.pauseMinutes > 0;
    // Strict blocking: stopping a break takes a long hold too.
    final blocker = _blocker!;
    final strict = blocker.strictNow;

    // The parts are built here, once per change of the timer, and only
    // placed and faded below on every frame of a transition: rebuilding
    // buttons and texts 60–120 times a second made Start, time's up and
    // the break stutter (v1.1.0).
    // The same top bar as last time unless the Hôm nay button came or
    // went: Flutter then skips its three buttons when the timer starts.
    final today = AppScope.of(context).notion.connected;
    if (_topBar == null || _topBarToday != today) {
      _topBarToday = today;
      _topBar = _TopBar(
        onSettings: widget.onSettings,
        onSummary: widget.onSummary,
        onCalendar: widget.onCalendar,
        onToday: today ? () => showTodaySheet(context) : null,
      );
    }
    final topBar = _topBar!;
    final restLabel = Text(
      state.restKind == RestKind.long ? 'Nghỉ dài' : 'Nghỉ ngắn',
      style: _textStyle(context, 20 * s, FontWeight.w800),
    );
    final pausedLabel = Text(
      'Tạm dừng',
      style: _textStyle(context, 20 * s, FontWeight.w800),
    );
    final digits = RepaintBoundary(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: _DigitsButton(
          enabled: _phase == TimerPhase.idle,
          adjusting: _adjusting,
          onTap: _adjusting ? _closeRuler : _openRuler,
          // Paused: the digits stand still and step back.
          child: AnimatedOpacity(
            opacity: paused ? 0.4 : 1,
            duration: const Duration(milliseconds: 250),
            child: RollingClock(
              text: _adjusting
                  ? formatClock(Duration(minutes: _draft))
                  : _digitsText(timer),
              roll: _roll && !_adjusting,
              style: TextStyle(
                fontSize: m.digitsFont,
                fontWeight: FontWeight.w800,
                height: 1.05,
                letterSpacing: -1.5 * m.scale,
                color: context.pomo.textPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ),
    );
    final rulerBody = _shrinkIf(
      landscape,
      width: size.width,
      alignment: Alignment.topCenter,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DurationRuler(
            minutes: _draft,
            min: PomoTask.minFocus,
            max: PomoTask.maxFocus,
            haptics: settings.haptics,
            onChanged: (m) => setState(() => _draft = m),
          ),
          SizedBox(height: 6 * s),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 24 * s),
            child: Text(
              'phút tập trung · ${timer.task.name}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _textStyle(context, 15 * s, FontWeight.w700),
            ),
          ),
        ],
      ),
    );
    final rulerDone = _Pill(
      label: 'Xong',
      onPressed: _closeRuler,
      scale: s,
      primary: true,
    );
    final idleDetails = _shrinkIf(
      landscape,
      width: size.width,
      alignment: Alignment.topCenter,
      child: _IdleDetails(timer: timer, scale: s, row: landscape),
    );
    final runningDetails = _shrinkIf(
      landscape,
      width: size.width,
      alignment: Alignment.topCenter,
      child: _running == TimerPhase.rest
          ? _RestDetails(timer: timer, blocker: blocker, scale: s)
          : _FocusDetails(timer: timer, blocker: blocker, scale: s),
    );
    final startControls = Flex(
      // Side by side on a screen turned sideways.
      direction: landscape ? Axis.horizontal : Axis.vertical,
      mainAxisSize: MainAxisSize.min,
      children: [
        _Pill(
          label: 'Bắt đầu',
          onPressed: () => _start(settings),
          scale: s,
          primary: true,
        ),
        if (state.cycle > 1 && timer.run == null) ...[
          SizedBox(width: 14 * s, height: 10 * s),
          _Pill(
            label: 'Về cycle 1',
            onPressed: timer.finish,
            scale: landscape ? s : s * 0.8,
            minWidth: 0,
          ),
        ],
      ],
    );
    final holdRest = HoldToStop(
      label: 'Giữ 10 giây để dừng nghỉ',
      holdFor: BlockerController.strictHold,
      scale: s,
      haptics: settings.haptics,
      onStop: timer.stopRest,
      child: const SizedBox.expand(),
    );
    final stopRest = _Pill(
      label: 'Dừng nghỉ',
      onPressed: timer.stopRest,
      scale: s,
    );
    // The same long hold on every device, blocking or not.
    final holdFocus = HoldToStop(
      label: 'Giữ 10 giây để dừng',
      holdFor: BlockerController.strictHold,
      scale: s,
      haptics: settings.haptics,
      onStop: _stopFocus,
      child: const SizedBox.expand(),
    );
    final pauseControl = _PauseControl(
      paused: paused,
      canPause: timer.canPause,
      pausesLeft: timer.pausesLeft,
      pauseMinutes: rules.pauseMinutes,
      pauseLeft: timer.pauseLeft,
      scale: s,
      row: landscape,
      onPause: () => _pause(settings),
      onResume: () => _resume(settings),
    );
    if (_phase == TimerPhase.focusDone) {
      _doneCard = RepaintBoundary(
        child: _DoneCard(timer: timer, size: size, scale: s),
      );
    }

    return AnimatedBuilder(
      animation: Listenable.merge([_run, _done, _ruler]),
      builder: (context, _) {
        final run = Curves.easeInOutCubic.transform(_run.value);
        final ruler = Curves.easeOutCubic.transform(_ruler.value);
        // Idle controls leave early and return late; running ones the
        // other way round. The ruler takes their place.
        final idleOnly =
            1 - Curves.easeOut.transform((_run.value / 0.45).clamp(0.0, 1.0));
        final idleShown = idleOnly * (1 - ruler);
        final runShown = Curves.easeIn.transform(
          ((_run.value - 0.55) / 0.45).clamp(0.0, 1.0),
        );
        final dim = (_done.value / 0.45).clamp(0.0, 1.0);
        final card = Curves.easeOutCubic.transform(
          ((_done.value - 0.45) / 0.55).clamp(0.0, 1.0),
        );
        // What the card covers leaves faster than the card arrives, so the
        // two never show through each other (no blur needed: v1.1.0).
        final covered = (card * 2.5).clamp(0.0, 1.0);
        final runningShown = runShown * (1 - covered);

        final digitsScale = lerpDouble(1, m.runDigits, run)!;
        final digitsY = lerpDouble(idleY, runY, run)!;
        final halfDigits = digitsHeight * digitsScale / 2;
        final belowTop = digitsY + halfDigits + 8 * s;
        final idleRoom = math.max(0.0, idleRowTop - 6 * s - belowTop);
        final runRoom = math.max(0.0, runRowTop - 6 * s - belowTop);

        // Kept while the card fades out after the good-job screen.
        final doneCard = _doneCard;
        if (_phase != TimerPhase.focusDone && card == 0) _doneCard = null;

        // What comes next is put in place, still invisible, on the frame
        // the timer changes (that frame is rebuilt anyway), not halfway
        // through the motion, where building it made the motion skip.
        final running = _phase == TimerPhase.focus || _phase == TimerPhase.rest;
        final showIdle = idleShown > 0 || (idle && _run.value > 0);
        final showRunning = runningShown > 0 || (running && card == 0);

        return Stack(
          children: [
            if (showIdle)
              Positioned(
                key: const ValueKey('top-bar'),
                left: 0,
                right: 0,
                top: 0,
                child: _Fade(opacity: idleShown, enabled: idle, child: topBar),
              ),
            if (showRunning && _running == TimerPhase.rest)
              Positioned(
                key: const ValueKey('rest-label'),
                left: 0,
                right: 0,
                top: 0,
                height: digitsY - halfDigits,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Opacity(opacity: runningShown, child: restLabel),
                ),
              ),
            if (showRunning && _running == TimerPhase.focus)
              Positioned(
                key: const ValueKey('paused-label'),
                left: 0,
                right: 0,
                top: 0,
                height: digitsY - halfDigits,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: AnimatedOpacity(
                    opacity: paused ? runningShown : 0,
                    duration: const Duration(milliseconds: 250),
                    child: pausedLabel,
                  ),
                ),
              ),
            _centeredAt(
              key: const ValueKey('digits'),
              y: digitsY,
              // The good-job card zooms in over the digits as they fade.
              child: Opacity(
                opacity: (1 - 0.55 * dim) * (1 - covered),
                child: Transform.scale(
                  scale: digitsScale * (1 - 0.08 * card),
                  child: digits,
                ),
              ),
            ),
            if (ruler > 0) ...[
              Positioned(
                key: const ValueKey('ruler'),
                left: 0,
                right: 0,
                top: belowTop,
                height: landscape ? idleRoom : null,
                child: IgnorePointer(
                  ignoring: !_adjusting,
                  child: Opacity(
                    opacity: ruler,
                    child: Transform.translate(
                      offset: Offset(0, 18 * s * (1 - ruler)),
                      child: rulerBody,
                    ),
                  ),
                ),
              ),
              _lower(
                key: const ValueKey('ruler-done'),
                landscape: landscape,
                y: startY,
                rowTop: idleRowTop,
                rowHeight: rowHeight,
                child: _Fade(
                  opacity: ruler,
                  enabled: _adjusting,
                  child: rulerDone,
                ),
              ),
            ],
            if (showIdle)
              Positioned(
                key: const ValueKey('idle-below'),
                left: 0,
                right: 0,
                top: belowTop,
                height: landscape ? idleRoom : null,
                child: _Fade(
                  opacity: idleShown,
                  enabled: idle,
                  child: idleDetails,
                ),
              ),
            if (showRunning)
              Positioned(
                key: const ValueKey('running-below'),
                left: 0,
                right: 0,
                top: belowTop,
                height: landscape ? runRoom : null,
                child: IgnorePointer(
                  ignoring: runningShown == 0,
                  child: Opacity(opacity: runningShown, child: runningDetails),
                ),
              ),
            if (showIdle)
              _lower(
                key: const ValueKey('start'),
                landscape: landscape,
                y: startY,
                rowTop: idleRowTop,
                rowHeight: rowHeight,
                child: _Fade(
                  opacity: idleShown,
                  enabled: idle,
                  child: startControls,
                ),
              ),
            if (_phase == TimerPhase.rest && strict)
              Positioned.fill(
                key: const ValueKey('hold-rest'),
                child: Opacity(opacity: runningShown, child: holdRest),
              )
            else if (showRunning && _running == TimerPhase.rest)
              _lower(
                key: const ValueKey('stop-rest'),
                landscape: landscape,
                y: m.lowerY(belowTop, portrait: 0.74),
                rowTop: runRowTop,
                rowHeight: rowHeight,
                child: _Fade(
                  opacity: runningShown,
                  enabled: _phase == TimerPhase.rest,
                  child: stopRest,
                ),
              ),
            if (_phase == TimerPhase.focus)
              Positioned.fill(
                key: const ValueKey('hold'),
                child: Opacity(opacity: runShown, child: holdFocus),
              ),
            // Above the hold layer, so a tap here pauses instead of holding.
            if (focusing && pausing)
              _lower(
                key: const ValueKey('pause'),
                landscape: landscape,
                y: m.lowerY(belowTop),
                rowTop: runRowTop,
                rowHeight: rowHeight,
                child: Opacity(opacity: runShown, child: pauseControl),
              ),
            if (doneCard != null &&
                (card > 0 || _phase == TimerPhase.focusDone))
              Positioned.fill(
                key: const ValueKey('done'),
                child: IgnorePointer(
                  ignoring: _phase != TimerPhase.focusDone || card < 0.3,
                  child: Opacity(
                    opacity: card,
                    child: Transform.scale(
                      scale: 1.18 - 0.18 * card,
                      child: doneCard,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  String _digitsText(TimerController timer) => switch (timer.state.phase) {
    TimerPhase.idle => formatClock(Duration(minutes: timer.task.focusMinutes)),
    TimerPhase.focusDone => formatClock(Duration.zero),
    TimerPhase.focus || TimerPhase.rest => formatClock(timer.remaining),
  };

  /// [child] centered on the line [y] across the whole width.
  static Widget _centeredAt({
    required Key key,
    required double y,
    required Widget child,
  }) {
    return Positioned(
      key: key,
      left: 0,
      right: 0,
      top: y,
      child: FractionalTranslation(
        translation: const Offset(0, -0.5),
        child: Center(child: child),
      ),
    );
  }

  /// The pause or stop-break control: centered on [y], or on its side in
  /// the row from [rowTop], shrunk to fit it.
  static Widget _lower({
    required Key key,
    required bool landscape,
    required double y,
    required double rowTop,
    required double rowHeight,
    required Widget child,
  }) {
    if (!landscape) return _centeredAt(key: key, y: y, child: child);
    return Positioned(
      key: key,
      left: 0,
      right: 0,
      top: rowTop,
      height: rowHeight,
      child: Center(
        child: FittedBox(fit: BoxFit.scaleDown, child: child),
      ),
    );
  }

  /// [child] laid out [width] wide and shrunk to the height it is given,
  /// when [shrink]; else as it is.
  static Widget _shrinkIf(
    bool shrink, {
    required double width,
    required Alignment alignment,
    required Widget child,
  }) {
    if (!shrink) return child;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignment,
      child: SizedBox(width: width, child: child),
    );
  }
}

TextStyle _textStyle(BuildContext context, double size, FontWeight weight) =>
    TextStyle(
      fontSize: size,
      fontWeight: weight,
      color: context.pomo.textSecondary,
    );

/// Fades [child] and lets it take touches only when [enabled].
/// Where the timer screen puts the digits and the controls around them,
/// for a screen of [size].
///
/// Portrait is laid out for a phone (about 360 × 740) and grows with the
/// screen. Landscape (Samsung or iPad turned sideways, a desktop window)
/// is laid out for about 560 × 350, so the clock fills the short side
/// instead of shrinking to fit a portrait layout: the digits may share
/// the top row with the corner buttons, and the controls sit closer.
@immutable
class StageMetrics {
  const StageMetrics._({
    required this.landscape,
    required this.scale,
    required this.idleY,
    required this.runY,
    required this.startY,
    required this.runDigits,
    required this.height,
    required this.ui,
  });

  factory StageMetrics.of(Size size) {
    final landscape = size.width >= size.height * 1.2;
    const topBarHeight = 56.0;
    if (landscape) {
      final s = math
          .min(size.width / 560, size.height / 350)
          .clamp(0.55, 2.0)
          .toDouble();
      final digits = 96 * s * 1.05;
      final idleY = math.max(size.height * 0.28, digits / 2 + 4);
      final below = idleY + digits / 2 + 8 * s;
      return StageMetrics._(
        landscape: true,
        scale: s,
        idleY: idleY,
        runY: size.height * 0.30,
        startY: math.max(size.height * 0.66, below + 112 * s),
        runDigits: 0.95,
        height: size.height,
        // The digits take the height; the words and buttons around them
        // need not grow with them (v1.1.0).
        ui: math.min(s, (s * 0.75).clamp(0.72, 1.4)),
      );
    }
    final s = math
        .min(size.width / 360, size.height / 740)
        .clamp(0.55, 1.6)
        .toDouble();
    final digits = 96 * s * 1.05;
    final idleY = math.max(size.height * 0.25, topBarHeight + digits / 2 + 4);
    // Room for the task, the cycle line and the banner under the digits.
    final below = idleY + digits / 2 + 8 * s;
    return StageMetrics._(
      landscape: false,
      scale: s,
      idleY: idleY,
      runY: size.height * 0.44,
      startY: math.max(size.height * 0.64, below + 150 * s),
      runDigits: 0.86,
      height: size.height,
      ui: s,
    );
  }

  final bool landscape;

  /// How much larger than a phone in portrait the clock is drawn.
  final double scale;

  /// The same for the words and buttons around it: as [scale] in
  /// portrait, smaller on a screen turned sideways.
  final double ui;

  /// The digits' center while idle, and while a focus or break runs.
  final double idleY;
  final double runY;

  /// The Start button's center.
  final double startY;

  /// The digits' size while running, against idle.
  final double runDigits;

  final double height;

  double get digitsFont => 96 * scale;
  double get digitsHeight => digitsFont * 1.05;

  /// The pause or stop-break button: low on the screen, but under what
  /// [belowTop] starts.
  double lowerY(double belowTop, {double portrait = 0.72}) => landscape
      ? math.max(height * 0.76, belowTop + 84 * scale)
      : math.max(height * portrait, belowTop + 110 * scale);
}

class _Fade extends StatelessWidget {
  const _Fade({
    required this.opacity,
    required this.enabled,
    required this.child,
  });

  final double opacity;
  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !enabled || opacity == 0,
      child: Opacity(opacity: opacity, child: child),
    );
  }
}

/// The idle digits: tap to set the focus length (and again to close).
class _DigitsButton extends StatelessWidget {
  const _DigitsButton({
    required this.enabled,
    required this.adjusting,
    required this.onTap,
    required this.child,
  });

  final bool enabled;
  final bool adjusting;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    return Semantics(
      button: true,
      hint: adjusting ? 'Xong' : 'Đổi thời gian tập trung',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: child,
      ),
    );
  }
}

/// The tomato pile behind the timer. It falls away off the bottom when a
/// cycle starts and rises back when the timer is idle again.
/// Like [SafeArea], but the same inset on the left and the right: a
/// phone on its side has the camera on one side only, and the clock
/// should still sit in the middle of the screen.
class _CenteredSafeArea extends StatelessWidget {
  const _CenteredSafeArea({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final side = math.max(pad.left, pad.right);
    return Padding(
      padding: EdgeInsets.fromLTRB(side, pad.top, side, pad.bottom),
      child: MediaQuery.removePadding(
        context: context,
        removeLeft: true,
        removeTop: true,
        removeRight: true,
        removeBottom: true,
        child: child,
      ),
    );
  }
}

class _PileLayer extends StatelessWidget {
  const _PileLayer({required this.run, required this.child});

  final Animation<double> run;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: run,
      builder: (context, child) {
        final shift = Curves.easeInCubic.transform(
          math.min(1.0, run.value / 0.65),
        );
        return Offstage(
          offstage: shift >= 1,
          child: FractionalTranslation(
            translation: Offset(0, shift),
            child: child,
          ),
        );
      },
      // Painted on its own layer: sliding it away at Start moves the layer
      // instead of painting every tomato again.
      child: RepaintBoundary(child: child),
    );
  }
}

class _Background extends StatelessWidget {
  const _Background({required this.phase, required this.child});

  final TimerPhase phase;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final colors = switch (phase) {
      TimerPhase.idle => [c.bgTop, c.bgBottom, c.bgBottom],
      TimerPhase.focus ||
      TimerPhase.rest => [c.runningTop, c.runningMid, c.runningBottom],
      TimerPhase.focusDone => [c.doneBg, c.doneBg, c.doneBg],
    };
    return AnimatedContainer(
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeInOut,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
          stops: const [0, 0.55, 1],
        ),
      ),
      child: child,
    );
  }
}

// Under the digits ------------------------------------------------------------

class _IdleDetails extends StatelessWidget {
  const _IdleDetails({
    required this.timer,
    required this.scale,
    this.row = false,
  });

  final TimerController timer;
  final double scale;

  /// Little height: the study session's note on one line.
  final bool row;

  @override
  Widget build(BuildContext context) {
    final state = timer.state;
    final s = scale;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _TaskChip(
          task: timer.task,
          scale: s,
          onTap: () => showTaskPicker(context),
        ),
        if (timer.run case final run?) ...[
          SizedBox(height: 10 * s),
          _RunNote(timer: timer, run: run, scale: s, row: row),
        ],
        if (state.totalCycles > 1) ...[
          SizedBox(height: 12 * s),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CycleDots(
                total: state.totalCycles,
                done: state.cycle - 1,
                current: state.cycle,
                size: 10 * s,
              ),
              SizedBox(width: 10 * s),
              Text(
                'Cycle ${state.cycle}/${state.totalCycles}',
                style: _textStyle(context, 14 * s, FontWeight.w700),
              ),
            ],
          ),
        ],
        if (state.restJustEnded) ...[
          SizedBox(height: 12 * s),
          _Banner('Hết giờ nghỉ · sẵn sàng chưa?', scale: s),
        ],
      ],
    );
  }
}

/// In a study session: which block is next, and a way out.
class _RunNote extends StatelessWidget {
  const _RunNote({
    required this.timer,
    required this.run,
    required this.scale,
    this.row = false,
  });

  final TimerController timer;
  final SessionRun run;
  final double scale;
  final bool row;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final block = run.blockAt(timer.state.cycle);
    final text = [
      run.title,
      if (run.blocks.length > 1)
        'block ${timer.runIndex + 1}/${run.blocks.length}',
      block.label,
    ].join(' · ');
    final leave = TextButton(
      onPressed: timer.leaveRun,
      child: Text(
        'Rời buổi này',
        style: TextStyle(fontSize: 14 * s, fontWeight: FontWeight.w800),
      ),
    );
    final note = Text(
      text,
      textAlign: TextAlign.center,
      maxLines: row ? 1 : 2,
      overflow: TextOverflow.ellipsis,
      style: _textStyle(context, 14 * s, FontWeight.w700),
    );
    if (row) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: 24 * s),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: note),
            SizedBox(width: 4 * s),
            leave,
          ],
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 24 * s),
          child: note,
        ),
        leave,
      ],
    );
  }
}

class _FocusDetails extends StatelessWidget {
  const _FocusDetails({
    required this.timer,
    required this.blocker,
    required this.scale,
  });

  final TimerController timer;
  final BlockerController blocker;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final state = timer.state;
    final s = scale;
    final run = timer.run;
    final info = [
      if (run != null) run.blockAt(state.cycle).label else timer.task.name,
      if (run != null && run.blocks.length > 1)
        'block ${timer.runIndex + 1}/${run.blocks.length}',
      if (state.totalCycles > 1) 'cycle ${state.cycle}/${state.totalCycles}',
      if (state.extending) 'thêm giờ',
    ].join(' · ');
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 24 * s),
          child: Text(
            info,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: _textStyle(context, 17 * s, FontWeight.w700),
          ),
        ),
        if (state.totalCycles > 1) ...[
          SizedBox(height: 14 * s),
          CycleDots(
            total: state.totalCycles,
            done: state.cycle - 1,
            current: state.cycle,
            size: 10 * s,
          ),
        ],
        _BlockNote(blocker: blocker, task: timer.task, scale: s),
      ],
    );
  }
}

/// "Đang chặn 5 app" under the focus (or break) details, or a hint when
/// the blocker still needs its permission.
class _BlockNote extends StatelessWidget {
  const _BlockNote({
    required this.blocker,
    required this.task,
    required this.scale,
  });

  final BlockerController blocker;
  final PomoTask task;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final note = blockNote(blocker, task);
    if (note == null) return const SizedBox.shrink();
    final s = scale;
    final c = context.pomo;
    final (text, ok) = note;
    return Padding(
      padding: EdgeInsets.fromLTRB(24 * s, 14 * s, 24 * s, 0),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            ok ? Icons.block_rounded : Icons.error_outline_rounded,
            size: 16 * s,
            color: c.textSecondary,
          ),
          SizedBox(width: 6 * s),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _textStyle(context, 14 * s, FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// What [_BlockNote] says: the text, and whether blocking works.
(String, bool)? blockNote(BlockerController blocker, PomoTask task) {
  final session = blocker.session;
  if (!blocker.supported || !task.blockApps || blocker.list.isEmpty) {
    return null;
  }
  if (!blocker.status.ready) return ('Chưa bật quyền chặn app', false);
  if (session == null) return null;
  final apps = session.ids.length;
  final words = session.keywords.length;
  final what = [
    if (apps > 0) '$apps app',
    if (words > 0) '$words từ khoá',
  ].join(' · ');
  return (
    blocker.strictNow ? 'Đang chặn $what · nghiêm ngặt' : 'Đang chặn $what',
    true,
  );
}

/// During focus: "Pause" with the pauses left, or while paused, "Resume"
/// and when the countdown goes on by itself.
///
/// The caption goes under the button, or beside it in a [row] (a phone on
/// its side has no height to spare).
class _PauseControl extends StatelessWidget {
  const _PauseControl({
    required this.paused,
    required this.canPause,
    required this.pausesLeft,
    required this.pauseMinutes,
    required this.pauseLeft,
    required this.scale,
    required this.onPause,
    required this.onResume,
    this.row = false,
  });

  final bool paused;
  final bool canPause;
  final int pausesLeft;
  final int pauseMinutes;
  final Duration pauseLeft;
  final double scale;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final bool row;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final caption = _textStyle(context, 14 * s, FontWeight.w700);
    if (paused) {
      return _pair(
        _Pill(label: 'Tiếp tục', onPressed: onResume, scale: s, primary: true),
        Text('Tự chạy tiếp sau ${formatClock(pauseLeft)}', style: caption),
      );
    }
    if (!canPause) {
      return Text(
        'Đã hết lượt tạm dừng',
        style: caption.copyWith(color: caption.color?.withValues(alpha: 0.6)),
      );
    }
    return _pair(
      _Pill(
        label: 'Tạm dừng',
        onPressed: onPause,
        scale: s * 0.85,
        minWidth: 0,
      ),
      Text(
        'còn $pausesLeft lần · tối đa $pauseMinutes phút',
        style: caption.copyWith(color: caption.color?.withValues(alpha: 0.75)),
      ),
    );
  }

  Widget _pair(Widget button, Widget caption) => row
      ? Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            button,
            SizedBox(width: 16 * scale),
            caption,
          ],
        )
      : Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            button,
            SizedBox(height: 10 * scale),
            caption,
          ],
        );
}

class _RestDetails extends StatelessWidget {
  const _RestDetails({
    required this.timer,
    required this.blocker,
    required this.scale,
  });

  final TimerController timer;
  final BlockerController blocker;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final state = timer.state;
    final s = scale;
    final next = state.isLastCycle
        ? 'Hết chuỗi · ${timer.task.name}'
        : 'Tiếp theo: cycle ${state.cycle + 1}/${state.totalCycles} · '
              '${timer.task.name}';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 24 * s),
          child: Text(
            next,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: _textStyle(context, 16 * s, FontWeight.w700),
          ),
        ),
        if (state.totalCycles > 1) ...[
          SizedBox(height: 14 * s),
          CycleDots(
            total: state.totalCycles,
            done: state.cycle,
            current: state.isLastCycle ? null : state.cycle + 1,
            size: 10 * s,
          ),
        ],
        // Only when breaks are blocked too.
        if (blocker.session != null)
          _BlockNote(blocker: blocker, task: timer.task, scale: s),
      ],
    );
  }
}

// Good job ----------------------------------------------------------------------

class _DoneCard extends StatelessWidget {
  const _DoneCard({
    required this.timer,
    required this.size,
    required this.scale,
  });

  final TimerController timer;
  final Size size;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final state = timer.state;
    final task = timer.task;
    final rest = timer.nextRest;
    final s = scale;
    final last = state.isLastCycle;

    final String primary;
    final VoidCallback onPrimary;
    String? tertiary;
    VoidCallback? onTertiary;
    if (rest != null) {
      final minutes = timer.restLength(rest).inMinutes;
      primary = rest == RestKind.long
          ? 'Nghỉ dài $minutes phút'
          : 'Nghỉ ngắn $minutes phút';
      onPrimary = timer.startRest;
      tertiary = last ? 'Bỏ qua nghỉ, kết thúc' : 'Bỏ qua nghỉ';
      onTertiary = timer.skipRest;
    } else if (last) {
      primary = 'Hoàn thành';
      onPrimary = timer.startRest;
    } else {
      primary = 'Cycle tiếp theo';
      onPrimary = timer.skipRest;
      tertiary = 'Để sau';
      onTertiary = timer.startRest;
    }

    final subtitle = state.totalCycles > 1
        ? 'Xong cycle ${state.cycle}/${state.totalCycles} · ${task.name}'
        : 'Xong · ${task.name}';

    final wide = size.width >= 560 && size.width > size.height * 1.05;
    final art = math.min(
      wide
          ? size.height * 0.56
          : math.min(size.width * 0.62, size.height * 0.36),
      300 * s,
    );
    final artCard = Container(
      width: art,
      height: art,
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(art * 0.13),
        border: Border.all(color: c.cardBorder, width: 6 * s),
        boxShadow: [
          BoxShadow(
            color: const Color(0x245E534A),
            blurRadius: 24 * s,
            offset: Offset(0, 10 * s),
          ),
        ],
      ),
      child: Center(child: TomatoMascot(size: art * 0.86, cheer: true)),
    );

    final align = wide ? CrossAxisAlignment.start : CrossAxisAlignment.center;
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: align,
      children: [
        Text(
          last && state.totalCycles > 1 ? 'Xong cả chuỗi!' : 'Làm tốt lắm!',
          style: TextStyle(
            fontSize: 34 * s,
            fontWeight: FontWeight.w900,
            color: c.textPrimary,
          ),
        ),
        SizedBox(height: 6 * s),
        Text(subtitle, style: _textStyle(context, 16 * s, FontWeight.w700)),
        if (state.totalCycles > 1) ...[
          SizedBox(height: 14 * s),
          CycleDots(total: state.totalCycles, done: state.cycle, size: 10 * s),
        ],
        SizedBox(height: 26 * s),
        _Pill(
          label: primary,
          onPressed: onPrimary,
          scale: s,
          primary: true,
          minWidth: 240,
        ),
        SizedBox(height: 12 * s),
        _Pill(
          label: '+5 phút',
          onPressed: timer.extend,
          scale: s,
          minWidth: 240,
        ),
        if (tertiary != null) ...[
          SizedBox(height: 6 * s),
          TextButton(
            onPressed: onTertiary,
            child: Text(
              tertiary,
              style: _textStyle(context, 15 * s, FontWeight.w700),
            ),
          ),
        ],
      ],
    );

    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: EdgeInsets.all(24 * s),
          child: wide
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    artCard,
                    SizedBox(width: 44 * s),
                    words,
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    artCard,
                    SizedBox(height: 26 * s),
                    words,
                  ],
                ),
        ),
      ),
    );
  }
}

// Pieces ------------------------------------------------------------------------

class _Banner extends StatelessWidget {
  const _Banner(this.text, {required this.scale});

  final String text;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return DecoratedBox(
      decoration: ShapeDecoration(color: c.pill, shape: const StadiumBorder()),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 16 * scale,
          vertical: 8 * scale,
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 14 * scale,
            fontWeight: FontWeight.w800,
            color: c.textPrimary,
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.onPressed,
    required this.scale,
    this.primary = false,
    this.minWidth = 200,
  });

  final String label;
  final VoidCallback onPressed;
  final double scale;
  final bool primary;
  final double minWidth;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: primary ? c.buttonPrimary : c.pill,
        foregroundColor: primary ? c.onButtonPrimary : c.textPrimary,
        minimumSize: Size(minWidth * scale, 56 * scale),
        padding: EdgeInsets.symmetric(horizontal: 32 * scale),
        shape: const StadiumBorder(),
        textStyle: TextStyle(
          fontFamily: PomoTheme.fontFamily,
          fontSize: 18 * scale,
          fontWeight: FontWeight.w800,
        ),
      ),
      child: Text(label),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    this.onSettings,
    this.onSummary,
    this.onCalendar,
    this.onToday,
  });

  final VoidCallback? onSettings;
  final VoidCallback? onSummary;
  final VoidCallback? onCalendar;

  /// Today's sessions from Notion (only once connected).
  final VoidCallback? onToday;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: [
          if (onSettings != null)
            RoundIconButton(
              icon: Icons.menu_rounded,
              tooltip: 'Cài đặt',
              onPressed: onSettings!,
            ),
          if (onToday != null) ...[
            const SizedBox(width: 10),
            RoundIconButton(
              icon: Icons.event_note_rounded,
              tooltip: 'Hôm nay (Notion)',
              onPressed: onToday!,
            ),
          ],
          const Spacer(),
          if (onSummary != null)
            RoundIconButton(
              icon: Icons.insights_rounded,
              tooltip: 'Thống kê',
              onPressed: onSummary!,
            ),
          if (onCalendar != null) ...[
            const SizedBox(width: 10),
            RoundIconButton(
              icon: Icons.calendar_month_rounded,
              tooltip: 'Lịch',
              onPressed: onCalendar!,
            ),
          ],
        ],
      ),
    );
  }
}

class _TaskChip extends StatelessWidget {
  const _TaskChip({
    required this.task,
    required this.scale,
    required this.onTap,
  });

  final PomoTask task;
  final double scale;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final s = scale;
    return Material(
      color: c.chip,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 16 * s, vertical: 8 * s),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10 * s,
                height: 10 * s,
                decoration: BoxDecoration(
                  color: Color(task.colorValue),
                  shape: BoxShape.circle,
                ),
              ),
              SizedBox(width: 8 * s),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: 220 * s),
                child: Text(
                  task.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 17 * s,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
              ),
              SizedBox(width: 2 * s),
              Icon(
                Icons.expand_more_rounded,
                size: 20 * s,
                color: c.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
