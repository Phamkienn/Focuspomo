import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'pile_world.dart';
import 'tilt.dart';
import 'tomato_art.dart';

/// One tomato for the pile: a saved focus session.
@immutable
class PileTomato {
  const PileTomato({
    required this.id,
    required this.sad,
    required this.focusedSeconds,
  });

  final String id;

  /// A stopped session: a yellow, worried tomato.
  final bool sad;
  final int focusedSeconds;

  /// Longer sessions make bigger tomatoes (25 minutes = 1).
  double get sizeFactor =>
      math.sqrt(focusedSeconds / 1500).clamp(0.8, 1.5).toDouble();

  @override
  bool operator ==(Object other) =>
      other is PileTomato &&
      other.id == id &&
      other.sad == sad &&
      other.focusedSeconds == focusedSeconds;

  @override
  int get hashCode => Object.hash(id, sad, focusedSeconds);

  @override
  String toString() => 'PileTomato($id${sad ? ' sad' : ''})';
}

/// The week's tomatoes, piled up at the bottom of the screen.
///
/// Every tomato is a small physics body: new ones drop in from the top
/// (with a light haptic tick when they land), the pile rolls the way the
/// device tilts (all the way to the top of the screen when it is held
/// upside down), and a finger pokes it about. While [active] is false (the
/// pile is hidden) nothing runs and new tomatoes wait; they drop in after
/// [dropDelay] once the pile shows again.
class TomatoPile extends StatefulWidget {
  const TomatoPile({
    super.key,
    required this.tomatoes,
    this.active = true,
    this.tilt = const NoTilt(),
    this.haptics = true,
    this.maxFill = 0.42,
    this.dropDelay = const Duration(milliseconds: 450),
  });

  /// Oldest first.
  final List<PileTomato> tomatoes;
  final bool active;
  final TiltSource tilt;
  final bool haptics;

  /// The most of the area the pile may cover. The oldest tomatoes leave
  /// to make room for new ones.
  final double maxFill;
  final Duration dropDelay;

  /// Tomato radius on a screen whose shorter side is [shortestSide], before
  /// the session's [PileTomato.sizeFactor].
  static double baseRadius(double shortestSide) =>
      (shortestSide * 0.06).clamp(17.0, 25.0).toDouble();

  /// The newest of [tomatoes] whose discs cover at most [maxFill] of [size],
  /// leaving room for the gaps between them.
  static List<PileTomato> fitting(
    List<PileTomato> tomatoes,
    Size size,
    double maxFill,
  ) {
    if (size.isEmpty) return const [];
    final base = baseRadius(size.shortestSide);
    final budget = size.width * size.height * maxFill * 0.75;
    var used = 0.0;
    var first = tomatoes.length;
    for (var i = tomatoes.length - 1; i >= 0; i--) {
      final r = base * tomatoes[i].sizeFactor;
      used += math.pi * r * r;
      if (used > budget) break;
      first = i;
    }
    return first == 0 ? tomatoes : tomatoes.sublist(first);
  }

  @override
  State<TomatoPile> createState() => TomatoPileState();
}

class TomatoPileState extends State<TomatoPile>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  /// The physics world (null before the first layout).
  @visibleForTesting
  PileWorld? get world => _world;

  /// Tomatoes waiting to drop in.
  @visibleForTesting
  int get waiting => _waiting.length;

  /// Whether the pile is animating (it stops when nothing moves).
  @visibleForTesting
  bool get ticking => _ticker.isActive;

  static const _popSeconds = 0.24;
  static const _dropGapSeconds = 0.16;

  late final Ticker _ticker = createTicker(_tick);
  late final ui.Picture _happy = TomatoArt.picture(sad: false);
  late final ui.Picture _sadPicture = TomatoArt.picture(sad: true);
  late final ui.Picture _gloss = TomatoArt.glossPicture();
  final _repaint = _Repaint();
  final _random = math.Random(7);
  final _gravity = TiltGravity();

  PileWorld? _world;
  Size _size = Size.zero;

  /// The screen rotation the world's places are in (see [PileWorld.turn]).
  int? _worldRotation;

  /// After the window changed, the screen may have turned: the world waits
  /// until both the rotation and its new size are known, then turns with
  /// the screen.
  bool _awaitingRotation = false, _resizePending = false;
  Size? _pendingSize;
  Timer? _rotationTimeout;

  /// What the world holds, by id.
  final _shown = <String, PileTomato>{};

  /// Ids waiting to drop in, oldest first, and the latest data for them.
  final _waiting = <String>[];
  var _wanted = <String, PileTomato>{};

  /// Tomatoes leaving the pile (a little pop).
  final _pops = <_Pop>[];

  List<PileTomato>? _syncedList;
  Size? _syncedSize;
  double? _syncedFill;

  /// Seconds the ticker has run (it pauses while nothing moves).
  double _now = 0;
  Duration _lastElapsed = Duration.zero;
  double _nextDrop = 0;

  StreamSubscription<(double, double, double)>? _tiltReadings;
  int _readings = 0;
  bool _foreground = true;
  bool _tickersEnabled = true;
  Offset? _lastPoke;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickersEnabled = TickerMode.valuesOf(context).enabled;
    _syncTilt();
  }

  @override
  void didUpdateWidget(TomatoPile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tilt != widget.tilt) _stopTilt();
    if (widget.active && !oldWidget.active) {
      _nextDrop = _now + widget.dropDelay.inMicroseconds / 1e6;
      _wake();
    }
    if (!widget.active) _pops.clear();
    _syncTilt();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncTilt();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _rotationTimeout?.cancel();
    _stopTilt();
    _ticker.dispose();
    _repaint.dispose();
    _happy.dispose();
    _sadPicture.dispose();
    _gloss.dispose();
    super.dispose();
  }

  // Tilt ---------------------------------------------------------------------

  void _syncTilt() {
    final listen = widget.active && _foreground && _tickersEnabled;
    if (listen && _tiltReadings == null) {
      _tiltReadings = widget.tilt.readings().listen(_onTilt);
      unawaited(_readRotation());
    } else if (!listen) {
      _stopTilt();
    }
  }

  void _stopTilt() {
    unawaited(_tiltReadings?.cancel());
    _tiltReadings = null;
  }

  /// The screen may turn (or not) as the device does: ask again now and
  /// then, and whenever the window changes.
  Future<void> _readRotation() async {
    final rotation = await widget.tilt.screenRotation();
    if (!mounted) return;
    // Just after a turn an iPad may still answer for the old way round.
    if (rotation != null && _answersOldWay(rotation)) return;
    _gravity.rotation = rotation;
    _awaitingRotation = false;
    _rotationTimeout?.cancel();
    _maybeTurn();
  }

  /// Whether [rotation] does not fit the window's shape, where answers lag.
  /// Only when the app fills the screen: in Split View the window's shape
  /// says nothing about the screen's.
  bool _answersOldWay(int rotation) {
    if (!widget.tilt.rotationLags) return false;
    final view = View.maybeOf(context);
    if (view == null || !fillsScreen(view.physicalSize, view.display.size)) {
      return false;
    }
    final s = view.physicalSize;
    return rotation.isOdd != (s.width > s.height);
  }

  /// A window of [window] fills a screen of [screen] (either way round).
  /// An unknown screen counts as filled.
  @visibleForTesting
  static bool fillsScreen(Size window, Size screen) {
    if (screen.isEmpty) return true;
    bool near(double a, double b) => (a - b).abs() <= b * 0.1;
    return (near(window.width, screen.width) &&
            near(window.height, screen.height)) ||
        (near(window.width, screen.height) &&
            near(window.height, screen.width));
  }

  @override
  void didChangeMetrics() {
    // Hold the world's size until this frame is laid out.
    _resizePending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _resizePending = false;
      if (mounted) _maybeTurn();
    });
    final view = View.maybeOf(context);
    final current = _gravity.rotation;
    if (_tiltReadings != null &&
        _readings > 0 &&
        view != null &&
        current != null &&
        _answersOldWay(current)) {
      // An iPad turned and still answers for the old way round: go by how
      // it is held until it answers right (the next answers check it).
      final s = view.physicalSize;
      _gravity.rotation = _gravity.rotationAfterTurn(
        landscape: s.width > s.height,
      );
    } else {
      _awaitingRotation = true;
      _rotationTimeout?.cancel();
      _rotationTimeout = Timer(const Duration(milliseconds: 600), () {
        _awaitingRotation = false;
        if (mounted) _maybeTurn();
      });
    }
    unawaited(_readRotation());
  }

  void _maybeTurn() {
    if (_awaitingRotation || _resizePending) return;
    _turnWorld();
  }

  /// Brings the world to the latest rotation and size: tomatoes keep their
  /// place in the world as the screen turns.
  void _turnWorld() {
    final world = _world;
    if (world == null) return;
    final size = _pendingSize ?? world.size;
    _pendingSize = null;
    final to = _gravity.rotation, from = _worldRotation;
    if (to != null) _worldRotation = to;
    final turns = to == null || from == null ? 0 : (to - from) % 4;
    if (turns == 0 && size == world.size) return;
    world.turn(turns, size);
    _wake();
  }

  void _onTilt((double, double, double) reading) {
    final world = _world;
    if (world == null || !mounted) return;
    if (++_readings % 25 == 0) unawaited(_readRotation());
    world.gravityDirection = _gravity.update(
      reading,
      landscape: _size.width > _size.height,
    );
    _wake();
  }

  // Frames -------------------------------------------------------------------

  bool get _needsFrames {
    if (!widget.active) return false;
    final world = _world;
    return _pops.isNotEmpty ||
        _waiting.isNotEmpty ||
        (world != null && !world.isAsleep && world.bodies.isNotEmpty);
  }

  void _wake() {
    if (_needsFrames && !_ticker.isActive) {
      _lastElapsed = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _lastElapsed).inMicroseconds / 1e6;
    _lastElapsed = elapsed;
    _now += dt;
    final world = _world;
    if (world != null && widget.active) {
      _dropWaiting(world);
      world.step(dt);
    }
    _pops.removeWhere((p) => _now - p.start >= _popSeconds);
    _repaint.notify();
    if (!_needsFrames) _ticker.stop();
  }

  // Tomatoes -----------------------------------------------------------------

  double _radiusFor(PileTomato t, Size size) =>
      TomatoPile.baseRadius(size.shortestSide) * t.sizeFactor;

  /// Brings the world in line with the widget: size, tomatoes in and out.
  void _sync(Size size) {
    if (identical(_syncedList, widget.tomatoes) &&
        _syncedSize == size &&
        _syncedFill == widget.maxFill) {
      return;
    }
    _syncedList = widget.tomatoes;
    _syncedSize = size;
    _syncedFill = widget.maxFill;
    _size = size;

    final fit = TomatoPile.fitting(widget.tomatoes, size, widget.maxFill);
    _wanted = {for (final t in fit) t.id: t};

    var world = _world;
    if (world == null) {
      // First layout: the pile is already there, at rest.
      _world = world = _settledWorld(size, fit);
      _worldRotation = _gravity.rotation;
      return;
    }
    if (size != world.size || _pendingSize != null) {
      _pendingSize = size;
      if (!_awaitingRotation) _turnWorld();
    }

    // Gone (deleted, a new week, or no more room): they pop.
    for (final id in _shown.keys.toList()) {
      if (_wanted.containsKey(id)) continue;
      _shown.remove(id);
      final body = world.remove(id);
      if (body != null && widget.active) _pops.add(_Pop(body, _now));
    }
    _waiting.removeWhere((id) => !_wanted.containsKey(id));

    for (final t in fit) {
      final old = _shown[t.id];
      if (old == null) {
        // New: drops in from the top (once the pile shows).
        if (!_waiting.contains(t.id)) _waiting.add(t.id);
      } else if (old != t) {
        // Edited session: same place, new size or face.
        final body = world.remove(t.id)!;
        world.add(
          PileBody(
            id: t.id,
            radius: _radiusFor(t, size),
            x: body.x,
            y: body.y,
            sad: t.sad,
            angle: body.angle,
          )..landed = true,
        );
        _shown[t.id] = t;
      }
    }
    _repaint.notify();
    _wake();
  }

  PileWorld _settledWorld(Size size, List<PileTomato> tomatoes) {
    final world = PileWorld(size: size);
    world.onLanding = _onLanding;
    // Loose rows from the floor up, in a mixed order, then let them settle.
    final order = [...tomatoes]..shuffle(math.Random(tomatoes.length));
    var x = 0.0, floor = size.height, rowHeight = 0.0;
    for (final t in order) {
      final r = _radiusFor(t, size);
      if (x + 2 * r > size.width && x > 0) {
        x = 0;
        floor -= rowHeight;
        rowHeight = 0;
      }
      world.add(
        PileBody(
          id: t.id,
          radius: r,
          x: x + r + _random.nextDouble() * 2,
          y: floor - r,
          sad: t.sad,
          angle: _random.nextDouble() * 2 * math.pi,
        )..landed = true,
      );
      _shown[t.id] = t;
      x += 2 * r + 1;
      rowHeight = math.max(rowHeight, 2 * r);
    }
    world.settle(maxSeconds: 4);
    return world;
  }

  void _dropWaiting(PileWorld world) {
    // Not while the world waits to turn to a new size.
    if (_waiting.isEmpty || _now < _nextDrop || _pendingSize != null) return;
    final t = _wanted[_waiting.removeAt(0)];
    _nextDrop = _now + _dropGapSeconds;
    if (t == null) return;
    final r = _radiusFor(t, _size);
    // In from the side gravity pulls away from (the top, held upright).
    final g = world.gravityDirection;
    final w = _size.width, h = _size.height;
    double along(double length) =>
        r + _random.nextDouble() * math.max(0.0, length - 2 * r);
    final (x, y) = g.dy.abs() >= g.dx.abs()
        ? (along(w), g.dy >= 0 ? -r - 4 : h + r + 4)
        : (g.dx >= 0 ? -r - 4 : w + r + 4, along(h));
    world.add(
      PileBody(
        id: t.id,
        radius: r,
        x: x,
        y: y,
        sad: t.sad,
        angle: _random.nextDouble() * 2 * math.pi,
        spin: (_random.nextDouble() - 0.5) * 3,
      ),
    );
    _shown[t.id] = t;
  }

  void _onLanding(PileBody body) {
    if (widget.haptics) unawaited(HapticFeedback.lightImpact());
  }

  // Touch --------------------------------------------------------------------

  void _poke(Offset at, {required bool firm}) {
    final world = _world;
    if (world == null || !widget.active) return;
    _lastPoke = at;
    final moved = firm
        ? world.poke(at)
        : world.poke(at, radius: 60, strength: 520);
    if (moved > 0) _wake();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.tomatoes.length;
    final sad = widget.tomatoes.where((t) => t.sad).length;
    return Semantics(
      container: true,
      label: count == 0
          ? 'Tuần này chưa có cà chua'
          : 'Tuần này: $count cà chua'
                '${sad > 0 ? ', $sad quả dừng sớm' : ''}',
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.hasBoundedWidth && box.hasBoundedHeight
              ? box.biggest
              : Size.zero;
          _sync(size);
          return Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (e) => _poke(e.localPosition, firm: true),
            onPointerMove: (e) {
              final last = _lastPoke;
              if (last == null || (e.localPosition - last).distance > 28) {
                _poke(e.localPosition, firm: false);
              }
            },
            onPointerUp: (_) => _lastPoke = null,
            onPointerCancel: (_) => _lastPoke = null,
            child: RepaintBoundary(
              child: CustomPaint(size: size, painter: _PilePainter(this)),
            ),
          );
        },
      ),
    );
  }
}

class _Pop {
  _Pop(this.body, this.start);

  final PileBody body;
  final double start;
}

class _Repaint extends ChangeNotifier {
  void notify() => notifyListeners();
}

class _PilePainter extends CustomPainter {
  _PilePainter(this._state) : super(repaint: _state._repaint);

  final TomatoPileState _state;

  @override
  void paint(Canvas canvas, Size size) {
    final world = _state._world;
    if (world == null) return;
    for (final b in world.bodies) {
      _paintTomato(canvas, b, 1);
    }
    for (final pop in _state._pops) {
      final t = ((_state._now - pop.start) / TomatoPileState._popSeconds).clamp(
        0.0,
        1.0,
      );
      // Swells a little, then shrinks away.
      final scale = t < 0.25
          ? 1 + 0.6 * t
          : 1.15 * math.pow(1 - (t - 0.25) / 0.75, 2);
      if (scale > 0.01) _paintTomato(canvas, pop.body, scale.toDouble());
    }
  }

  void _paintTomato(Canvas canvas, PileBody b, double scale) {
    canvas
      ..save()
      ..translate(b.x, b.y)
      ..scale(b.radius / TomatoArt.radius * scale)
      ..save()
      ..rotate(b.angle)
      ..drawPicture(b.sad ? _state._sadPicture : _state._happy)
      ..restore()
      ..drawPicture(_state._gloss)
      ..restore();
  }

  @override
  bool shouldRepaint(_PilePainter oldDelegate) => oldDelegate._state != _state;
}
