import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../domain/timer_engine.dart';
import '../calendar/calendar_screen.dart';
import '../pile/tilt.dart';
import '../settings/settings_screen.dart';
import '../summary/summary_screen.dart';
import '../timer/timer_controller.dart';
import '../timer/timer_screen.dart';

/// The timer is home; the other screens sit around it.
///
/// ```
///   Settings  ◀ swipe right ─ Timer ─ swipe left ▶  Calendar
///                               │ swipe up
///                               ▼
///                            Summary
/// ```
/// Swiping works while the timer is idle or on a break (a running focus
/// cycle keeps the screen to itself). Every screen also has buttons, and
/// Android's back gesture returns to the timer.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, this.tilt});

  /// Accelerometer for the pile (the device's own when null).
  final TiltSource? tilt;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell>
    with SingleTickerProviderStateMixin {
  static const settingsPage = 0, timerPage = 1, calendarPage = 2;
  static const _pageTime = Duration(milliseconds: 380);

  final _pages = PageController(initialPage: timerPage);

  late final TiltSource _tilt = widget.tilt ?? SensorTilt.forThisDevice();

  /// 0 = closed, 1 = the summary covers the timer.
  late final AnimationController _summary = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  )..addListener(_onSummaryMoved);

  TimerController? _timer;
  int _page = timerPage;
  bool _canSwipe = true;

  /// The duration ruler is open on the timer: drags belong to it.
  bool _adjusting = false;
  bool _timerVisible = true;
  double _height = 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final timer = AppScope.of(context).timer;
    if (identical(timer, _timer)) return;
    _timer?.removeListener(_onTimer);
    _timer = timer..addListener(_onTimer);
    _canSwipe = _swipeAllowed(timer.state.phase) && !_adjusting;
  }

  @override
  void dispose() {
    _timer?.removeListener(_onTimer);
    _pages.dispose();
    _summary.dispose();
    super.dispose();
  }

  static bool _swipeAllowed(TimerPhase phase) =>
      phase == TimerPhase.idle || phase == TimerPhase.rest;

  void _onTimer() {
    final can = _swipeAllowed(_timer!.state.phase) && !_adjusting;
    if (can == _canSwipe) return;
    setState(() => _canSwipe = can);
    // A cycle started from elsewhere: bring the timer back.
    if (!can) {
      if (_summary.value > 0) _closeSummary();
      if (_page != timerPage) _goTo(timerPage);
    }
  }

  void _onSummaryMoved() {
    final visible = _page == timerPage && _summary.value < 0.999;
    if (visible != _timerVisible) setState(() => _timerVisible = visible);
  }

  void _goTo(int page) {
    if (!_pages.hasClients) return;
    _pages.animateToPage(page, duration: _pageTime, curve: Curves.easeOutCubic);
  }

  void _openSummary() => _summary.animateTo(1, curve: Curves.easeOutCubic);

  void _closeSummary() => _summary.animateBack(0, curve: Curves.easeOutCubic);

  /// A drag on the timer (up) or on the summary (down).
  void _pull(double dy) {
    _summary.value = (_summary.value - dy / _height).clamp(0.0, 1.0);
  }

  void _release(double velocity) {
    final v = velocity / _height; // screens per second, down is positive
    if (v < -0.8 || (v.abs() <= 0.8 && _summary.value > 0.4)) {
      _summary.animateTo(1, curve: Curves.easeOutCubic);
    } else {
      _closeSummary();
    }
  }

  @override
  Widget build(BuildContext context) {
    final atHome = _page == timerPage && _summary.value == 0;
    return PopScope(
      canPop: atHome,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_summary.value > 0) {
          _closeSummary();
        } else {
          _goTo(timerPage);
        }
      },
      child: LayoutBuilder(
        builder: (context, box) {
          _height = box.maxHeight;
          final pages = ScrollConfiguration(
            // Windows: drag with the mouse too.
            behavior: ScrollConfiguration.of(context)
                .copyWith(dragDevices: PointerDeviceKind.values.toSet()),
            child: PageView(
              controller: _pages,
              physics: _canSwipe
                  ? const PageScrollPhysics()
                  : const NeverScrollableScrollPhysics(),
              onPageChanged: (page) => setState(() {
                _page = page;
                _onSummaryMoved();
              }),
              children: [
                SettingsScreen(
                  onBack: () => _goTo(timerPage),
                  tiltAvailable: _tilt is! NoTilt,
                ),
                _KeepAlive(
                  child: GestureDetector(
                    onVerticalDragUpdate: _canSwipe && _page == timerPage
                        ? (d) => _pull(d.delta.dy)
                        : null,
                    onVerticalDragEnd: _canSwipe && _page == timerPage
                        ? (d) => _release(d.velocity.pixelsPerSecond.dy)
                        : null,
                    child: TimerScreen(
                      visible: _timerVisible,
                      tilt: _tilt,
                      onSettings: () => _goTo(settingsPage),
                      onSummary: _openSummary,
                      onCalendar: () => _goTo(calendarPage),
                      onAdjusting: (adjusting) => setState(() {
                        _adjusting = adjusting;
                        _canSwipe =
                            _swipeAllowed(_timer!.state.phase) && !adjusting;
                      }),
                    ),
                  ),
                ),
                CalendarScreen(onBack: () => _goTo(timerPage)),
              ],
            ),
          );
          return AnimatedBuilder(
            animation: _summary,
            builder: (context, child) {
              final v = _summary.value;
              return Stack(
                children: [
                  // The timer slides up and fades as the summary rises.
                  Transform.translate(
                    offset: Offset(0, -v * _height * 0.18),
                    child: Opacity(opacity: 1 - 0.7 * v, child: child),
                  ),
                  if (v > 0)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: (1 - v) * _height,
                      height: _height,
                      child: SummaryScreen(
                        onClose: _closeSummary,
                        onPull: _pull,
                        onRelease: _release,
                      ),
                    ),
                ],
              );
            },
            child: pages,
          );
        },
      ),
    );
  }
}

/// Keeps the timer page (and its tomato pile) alive while another page
/// shows.
class _KeepAlive extends StatefulWidget {
  const _KeepAlive({required this.child});

  final Widget child;

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
