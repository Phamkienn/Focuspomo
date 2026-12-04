import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../build_info.dart';
import '../../domain/task.dart';
import '../../domain/timer_engine.dart';
import '../../theme/pomo_theme.dart';
import '../tasks/task_picker_sheet.dart';
import 'clock_text.dart';
import 'cycle_dots.dart';
import 'hold_to_stop.dart';
import 'timer_controller.dart';
import 'today_summary.dart';
import 'tomato_mascot.dart';

/// The home screen: idle → focus → "good job" → break → idle.
class TimerScreen extends StatelessWidget {
  const TimerScreen({super.key});

  static void comingSoon(BuildContext context, String feature) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$feature sẽ có ở Phase 1b')));
  }

  @override
  Widget build(BuildContext context) {
    final timer = AppScope.of(context).timer;
    return ListenableBuilder(
      listenable: timer,
      builder: (context, _) {
        final state = timer.state;
        return Scaffold(
          body: _Background(
            phase: state.phase,
            child: SafeArea(
              child: LayoutBuilder(
                builder: (context, box) {
                  // Designed on a 360 x 740 phone; grows on iPad and Windows.
                  final scale = math
                      .min(box.maxWidth / 360, box.maxHeight / 740)
                      .clamp(0.7, 1.6)
                      .toDouble();
                  return AnimatedSwitcher(
                    duration: const Duration(milliseconds: 350),
                    switchInCurve: Curves.easeOut,
                    switchOutCurve: Curves.easeIn,
                    child: switch (state.phase) {
                      TimerPhase.idle => _IdleView(
                        key: const ValueKey('idle'),
                        timer: timer,
                        scale: scale,
                      ),
                      TimerPhase.focus => _FocusView(
                        key: const ValueKey('focus'),
                        timer: timer,
                        scale: scale,
                      ),
                      TimerPhase.focusDone => _DoneView(
                        key: const ValueKey('done'),
                        timer: timer,
                        scale: scale,
                      ),
                      TimerPhase.rest => _RestView(
                        key: const ValueKey('rest'),
                        timer: timer,
                        scale: scale,
                      ),
                    },
                  );
                },
              ),
            ),
          ),
        );
      },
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
      duration: const Duration(milliseconds: 500),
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

// Idle ----------------------------------------------------------------------

class _IdleView extends StatelessWidget {
  const _IdleView({super.key, required this.timer, required this.scale});

  final TimerController timer;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final state = timer.state;
    final task = timer.task;
    final s = scale;
    return Column(
      children: [
        _TopBar(
          onSettings: () => TimerScreen.comingSoon(context, 'Cài đặt'),
          onCalendar: () => TimerScreen.comingSoon(context, 'Lịch và thống kê'),
        ),
        Expanded(
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _Digits(
                    formatClock(Duration(minutes: task.focusMinutes)),
                    scale: s,
                  ),
                  SizedBox(height: 6 * s),
                  _TaskChip(
                    task: task,
                    scale: s,
                    onTap: () => showTaskPicker(context),
                  ),
                  if (state.totalCycles > 1) ...[
                    SizedBox(height: 14 * s),
                    _CycleLine(
                      text: 'Cycle ${state.cycle}/${state.totalCycles}',
                      dots: CycleDots(
                        total: state.totalCycles,
                        done: state.cycle - 1,
                        current: state.cycle,
                        size: 10 * s,
                      ),
                      scale: s,
                    ),
                  ],
                  if (state.restJustEnded) ...[
                    SizedBox(height: 12 * s),
                    _Banner('Hết giờ nghỉ · sẵn sàng chưa?', scale: s),
                  ],
                  SizedBox(height: 26 * s),
                  TomatoMascot(size: 180 * s),
                  SizedBox(height: 24 * s),
                  _Pill(
                    label: 'Bắt đầu',
                    onPressed: timer.start,
                    scale: s,
                    primary: true,
                  ),
                  if (state.cycle > 1) ...[
                    SizedBox(height: 4 * s),
                    TextButton(
                      onPressed: timer.finish,
                      child: Text(
                        'Về cycle 1',
                        style: TextStyle(
                          fontSize: 14 * s,
                          fontWeight: FontWeight.w700,
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        TodaySummary(scale: s),
        Padding(
          padding: const EdgeInsets.only(bottom: 10, top: 4),
          child: Text(
            BuildInfo.label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: c.textSecondary.withValues(alpha: 0.8),
            ),
          ),
        ),
      ],
    );
  }
}

// Focus ---------------------------------------------------------------------

class _FocusView extends StatelessWidget {
  const _FocusView({super.key, required this.timer, required this.scale});

  final TimerController timer;
  final double scale;

  void _stop(BuildContext context) {
    final saved = timer.stopFocus();
    if (!saved) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Chưa đủ 1 phút nên không lưu')),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final state = timer.state;
    final s = scale;
    final info = [
      timer.task.name,
      if (state.totalCycles > 1) 'cycle ${state.cycle}/${state.totalCycles}',
      if (state.extending) 'thêm giờ',
    ].join(' · ');
    return HoldToStop(
      label: 'Giữ để dừng',
      scale: s,
      onStop: () => _stop(context),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Digits(formatClock(timer.remaining), scale: s * 1.15),
              SizedBox(height: 10 * s),
              Text(
                info,
                style: TextStyle(
                  fontSize: 17 * s,
                  fontWeight: FontWeight.w700,
                  color: c.textSecondary,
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
            ],
          ),
        ),
      ),
    );
  }
}

// Good job ------------------------------------------------------------------

class _DoneView extends StatelessWidget {
  const _DoneView({super.key, required this.timer, required this.scale});

  final TimerController timer;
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

    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: EdgeInsets.all(24 * s),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TomatoMascot(size: 170 * s),
              SizedBox(height: 18 * s),
              Text(
                last && state.totalCycles > 1
                    ? 'Xong cả chuỗi!'
                    : 'Làm tốt lắm!',
                style: TextStyle(
                  fontSize: 34 * s,
                  fontWeight: FontWeight.w900,
                  color: c.textPrimary,
                ),
              ),
              SizedBox(height: 6 * s),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 16 * s,
                  fontWeight: FontWeight.w700,
                  color: c.textSecondary,
                ),
              ),
              if (state.totalCycles > 1) ...[
                SizedBox(height: 14 * s),
                CycleDots(
                  total: state.totalCycles,
                  done: state.cycle,
                  size: 10 * s,
                ),
              ],
              SizedBox(height: 28 * s),
              _Pill(
                label: primary,
                onPressed: onPrimary,
                scale: s,
                primary: true,
              ),
              SizedBox(height: 12 * s),
              _Pill(label: '+5 phút', onPressed: timer.extend, scale: s),
              if (tertiary != null) ...[
                SizedBox(height: 6 * s),
                TextButton(
                  onPressed: onTertiary,
                  child: Text(
                    tertiary,
                    style: TextStyle(
                      fontSize: 15 * s,
                      fontWeight: FontWeight.w700,
                      color: c.textSecondary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// Break ---------------------------------------------------------------------

class _RestView extends StatelessWidget {
  const _RestView({super.key, required this.timer, required this.scale});

  final TimerController timer;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final state = timer.state;
    final s = scale;
    final next = state.isLastCycle
        ? 'Hết chuỗi · ${timer.task.name}'
        : 'Tiếp theo: cycle ${state.cycle + 1}/${state.totalCycles} · '
              '${timer.task.name}';
    return Column(
      children: [
        Expanded(
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    state.restKind == RestKind.long ? 'Nghỉ dài' : 'Nghỉ ngắn',
                    style: TextStyle(
                      fontSize: 20 * s,
                      fontWeight: FontWeight.w800,
                      color: c.textSecondary,
                    ),
                  ),
                  SizedBox(height: 4 * s),
                  _Digits(formatClock(timer.remaining), scale: s * 1.15),
                  SizedBox(height: 10 * s),
                  Text(
                    next,
                    style: TextStyle(
                      fontSize: 16 * s,
                      fontWeight: FontWeight.w700,
                      color: c.textSecondary,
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
                ],
              ),
            ),
          ),
        ),
        _Pill(label: 'Dừng nghỉ', onPressed: timer.stopRest, scale: s),
        SizedBox(height: 36 * s),
      ],
    );
  }
}

// Pieces --------------------------------------------------------------------

class _Digits extends StatelessWidget {
  const _Digits(this.text, {required this.scale});

  final String text;
  final double scale;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 96 * scale,
        fontWeight: FontWeight.w800,
        height: 1.05,
        letterSpacing: -1.5 * scale,
        color: context.pomo.textPrimary,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

class _CycleLine extends StatelessWidget {
  const _CycleLine({
    required this.text,
    required this.dots,
    required this.scale,
  });

  final String text;
  final Widget dots;
  final double scale;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        dots,
        SizedBox(width: 10 * scale),
        Text(
          text,
          style: TextStyle(
            fontSize: 14 * scale,
            fontWeight: FontWeight.w700,
            color: context.pomo.textSecondary,
          ),
        ),
      ],
    );
  }
}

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
  });

  final String label;
  final VoidCallback onPressed;
  final double scale;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: primary ? c.buttonPrimary : c.pill,
        foregroundColor: primary ? c.onButtonPrimary : c.textPrimary,
        minimumSize: Size(200 * scale, 56 * scale),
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
  const _TopBar({required this.onSettings, required this.onCalendar});

  final VoidCallback onSettings;
  final VoidCallback onCalendar;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: [
          _RoundIconButton(
            icon: Icons.menu_rounded,
            tooltip: 'Cài đặt',
            onPressed: onSettings,
          ),
          const Spacer(),
          _RoundIconButton(
            icon: Icons.calendar_month_rounded,
            tooltip: 'Lịch',
            onPressed: onCalendar,
          ),
        ],
      ),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return Material(
      color: c.chip,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: IconButton(
        icon: Icon(icon),
        color: c.textPrimary,
        tooltip: tooltip,
        onPressed: onPressed,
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
