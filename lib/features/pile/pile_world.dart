import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

/// A side of the pile's box.
enum PileEdge { left, top, right, bottom }

/// One tomato in the pile: a disc that falls, bounces a little and rolls.
///
/// Units are logical pixels and seconds; y grows downwards like the screen.
class PileBody {
  PileBody({
    required this.id,
    required this.radius,
    required this.x,
    required this.y,
    this.sad = false,
    this.angle = 0,
    this.vx = 0,
    this.vy = 0,
    this.spin = 0,
  }) : invMass = 1 / (radius * radius),
       // Solid disc: I = m r² / 2 with m = r².
       invInertia = 2 / (radius * radius * radius * radius);

  final String id;
  final double radius;

  /// A stopped session: drawn as a yellow, sad tomato.
  final bool sad;

  final double invMass;
  final double invInertia;

  double x, y;

  /// Radians, clockwise on screen.
  double angle;
  double vx, vy;

  /// Radians per second, clockwise on screen.
  double spin;

  /// A body dropped in from outside the box comes in through this edge,
  /// which lets it pass. Once it is fully inside (null) every edge holds it.
  PileEdge? entering;

  bool get inside => entering == null;

  /// Set by [PileWorld] on the first hard landing (for a haptic tick).
  bool landed = false;

  double get speed => math.sqrt(vx * vx + vy * vy);
}

/// A tiny 2D physics world for the tomato pile: discs, gravity in any
/// direction on the screen, friction, and the four sides of the box as walls.
///
/// Sequential impulses with clamped accumulated impulses, then a position
/// pass. Small and deterministic, which is all a pile of tomatoes needs.
class PileWorld {
  PileWorld({required this._size, this.gravityStrength = 2400});

  /// Gravity in px/s². A drop through a phone screen takes about 0.7 s.
  final double gravityStrength;

  static const _maxSubstep = 1 / 120;
  static const _velocityIterations = 10;
  static const _positionIterations = 4;
  static const _friction = 0.6;
  static const _restitution = 0.25;

  /// Below this approach speed contacts don't bounce (no resting jitter).
  static const _bounceThreshold = 120.0;
  static const _slop = 0.4;

  /// Bodies this close count as touching, so a resting tomato doesn't fall
  /// a little between two steps and jitter (speculative contacts).
  static const _margin = 3.0;
  static const _baumgarte = 0.35;
  static const _maxCorrection = 6.0;
  static const _maxSpeed = 2400.0;
  static const _sleepSpeed = 6.0;
  static const _sleepAfter = 0.45;

  final List<PileBody> bodies = [];
  Size _size;
  Offset _gravityDir = const Offset(0, 1);
  bool _asleep = false;
  double _quiet = 0;
  final _contacts = <_Contact>[];

  /// Impulses of the last step by contact, to start the next solve from
  /// (warm starting: a tall pile holds still instead of sagging).
  var _warm = <int, (double, double)>{};

  /// Called once per body the first time it lands hard after being dropped.
  void Function(PileBody body)? onLanding;

  Size get size => _size;

  set size(Size value) {
    if (value == _size) return;
    _size = value;
    _keepInside();
    wake();
  }

  /// The screen's picture turned by [quarterTurns] (counted like the
  /// screen rotation in tilt.dart: the picture of rotation r + 1 is that of
  /// r turned a quarter left) and the box is now [newSize].
  ///
  /// Every tomato keeps its place in the world, so a pile resting on the
  /// side that went down stays at the bottom, instead of being squeezed
  /// against whatever side of the new box is nearest.
  void turn(int quarterTurns, Size newSize) {
    final d = quarterTurns % 4;
    final w = _size.width, h = _size.height;
    if (d != 0 && w > 0 && h > 0) {
      for (final b in bodies) {
        var u = b.x / w, v = b.y / h, vx = b.vx, vy = b.vy;
        var edge = b.entering;
        for (var i = 0; i < d; i++) {
          (u, v) = (v, 1 - u);
          (vx, vy) = (vy, -vx);
          edge = switch (edge) {
            PileEdge.left => PileEdge.bottom,
            PileEdge.top => PileEdge.left,
            PileEdge.right => PileEdge.top,
            PileEdge.bottom => PileEdge.right,
            null => null,
          };
        }
        b
          ..x = u * newSize.width
          ..y = v * newSize.height
          ..vx = vx
          ..vy = vy
          ..angle = (b.angle - d * math.pi / 2) % (2 * math.pi)
          ..entering = edge;
      }
      var g = _gravityDir;
      for (var i = 0; i < d; i++) {
        g = Offset(g.dy, -g.dx);
      }
      _gravityDir = g;
      _warm = {}; // contacts change
    }
    _size = newSize;
    _keepInside();
    wake();
  }

  void _keepInside() {
    final value = _size;
    for (final b in bodies) {
      if (b.entering != PileEdge.left) b.x = math.max(b.x, b.radius);
      if (b.entering != PileEdge.right) {
        b.x = math.min(b.x, math.max(b.radius, value.width - b.radius));
      }
      if (b.entering != PileEdge.top) b.y = math.max(b.y, b.radius);
      if (b.entering != PileEdge.bottom) {
        b.y = math.min(b.y, math.max(b.radius, value.height - b.radius));
      }
    }
  }

  Offset get gravityDirection => _gravityDir;

  /// Unit vector on screen. Small changes are ignored so a phone lying on
  /// a table doesn't keep the pile awake.
  set gravityDirection(Offset dir) {
    final length = dir.distance;
    if (length < 1e-6) return;
    final unit = dir / length;
    if ((unit - _gravityDir).distance < 0.015) return;
    _gravityDir = unit;
    wake();
  }

  /// True while nothing moves: the caller can stop its frame loop.
  bool get isAsleep => _asleep;

  /// A body outside the box comes in through the edge it is beyond.
  void add(PileBody body) {
    final r = body.radius;
    body.entering ??= body.y - r < 0
        ? PileEdge.top
        : body.y + r > _size.height
        ? PileEdge.bottom
        : body.x - r < 0
        ? PileEdge.left
        : body.x + r > _size.width
        ? PileEdge.right
        : null;
    bodies.add(body);
    wake();
  }

  PileBody? remove(String id) {
    final i = bodies.indexWhere((b) => b.id == id);
    if (i < 0) return null;
    _warm = {}; // indices shift
    wake();
    return bodies.removeAt(i);
  }

  void wake() {
    _asleep = false;
    _quiet = 0;
  }

  /// Pushes bodies near [at] away from it, like a finger poking the pile.
  /// Returns how many bodies moved.
  int poke(Offset at, {double radius = 90, double strength = 900}) {
    var moved = 0;
    for (final b in bodies) {
      final dx = b.x - at.dx, dy = b.y - at.dy;
      final d = math.sqrt(dx * dx + dy * dy);
      final reach = radius + b.radius;
      if (d >= reach) continue;
      final falloff = 1 - d / reach;
      final g = _gravityDir;
      final nx = d < 1e-3 ? -g.dx : dx / d;
      final ny = d < 1e-3 ? -g.dy : dy / d;
      // Mostly away from the finger, with a hop against gravity so the pile
      // loosens.
      b.vx += (nx - 0.6 * g.dx) * strength * falloff;
      b.vy += (ny - 0.6 * g.dy) * strength * falloff;
      b.spin += (nx >= 0 ? 1 : -1) * 6 * falloff;
      moved++;
    }
    if (moved > 0) wake();
    return moved;
  }

  /// Advances the world by [dt] seconds (split into small equal steps).
  void step(double dt) {
    if (_asleep || bodies.isEmpty || dt <= 0) return;
    final clamped = math.min(dt, 1 / 20);
    final n = math.max(1, (clamped / _maxSubstep).ceil());
    final h = clamped / n;
    for (var i = 0; i < n && !_asleep; i++) {
      _substep(h);
    }
  }

  /// Runs without drawing until everything rests (or [maxSeconds] pass).
  void settle({double maxSeconds = 6}) {
    var t = 0.0;
    while (!_asleep && t < maxSeconds && bodies.isNotEmpty) {
      step(1 / 60);
      t += 1 / 60;
    }
  }

  // Internals ---------------------------------------------------------------

  void _substep(double h) {
    final gx = _gravityDir.dx * gravityStrength;
    final gy = _gravityDir.dy * gravityStrength;
    final linearDamp = 1 / (1 + h * 0.15);
    final angularDamp = 1 / (1 + h * 0.6);

    for (final b in bodies) {
      b.vx = (b.vx + gx * h) * linearDamp;
      b.vy = (b.vy + gy * h) * linearDamp;
      b.spin *= angularDamp;
      final speed = b.speed;
      if (speed > _maxSpeed) {
        b.vx *= _maxSpeed / speed;
        b.vy *= _maxSpeed / speed;
      }
    }

    _collide();
    // Bounce targets come from the velocities before any warm start.
    for (final c in _contacts) {
      c.prepare(bodies, h, _size);
    }
    for (final c in _contacts) {
      final warm = _warm[c.key];
      if (warm != null) c.warmStart(bodies, warm.$1, warm.$2);
    }
    for (var it = 0; it < _velocityIterations; it++) {
      for (final c in _contacts) {
        c.solveVelocity(bodies, _friction);
      }
    }
    _warm = {
      for (final c in _contacts)
        if (c.jn > 0) c.key: (c.jn, c.jt),
    };

    // Rolling resistance for bodies resting on something.
    final rollingDamp = 1 / (1 + h * 2.5);
    for (final c in _contacts) {
      if (c.jn > 0) {
        bodies[c.a].spin *= rollingDamp;
        if (c.b >= 0) bodies[c.b].spin *= rollingDamp;
      }
    }

    final onLanding = this.onLanding;
    for (final c in _contacts) {
      if (onLanding == null || c.gap > 0 || c.approach < 260) continue;
      for (final i in [c.a, c.b]) {
        if (i < 0) continue;
        final b = bodies[i];
        if (!b.landed) {
          b.landed = true;
          onLanding(b);
        }
      }
    }

    for (final b in bodies) {
      b.x += b.vx * h;
      b.y += b.vy * h;
      b.angle = (b.angle + b.spin * h) % (2 * math.pi);
      if (b.entering != null && _passedEdge(b)) b.entering = null;
    }

    for (var it = 0; it < _positionIterations; it++) {
      for (final c in _contacts) {
        c.solvePosition(bodies, _size);
      }
    }

    var fastest = 0.0;
    for (final b in bodies) {
      fastest = math.max(fastest, b.speed);
      fastest = math.max(fastest, (b.spin * b.radius).abs());
    }
    if (fastest < _sleepSpeed) {
      _quiet += h;
      if (_quiet >= _sleepAfter) {
        _asleep = true;
        for (final b in bodies) {
          b
            ..vx = 0
            ..vy = 0
            ..spin = 0;
        }
      }
    } else {
      _quiet = 0;
    }
  }

  /// Fully inside past the edge it came through, or pulled back out
  /// through it: from now on that edge holds it like the others.
  bool _passedEdge(PileBody b) {
    final r = b.radius, g = _gravityDir;
    return switch (b.entering!) {
      PileEdge.top => b.y - r >= 0 || g.dy < -0.3,
      PileEdge.bottom => b.y + r <= _size.height || g.dy > 0.3,
      PileEdge.left => b.x - r >= 0 || g.dx < -0.3,
      PileEdge.right => b.x + r <= _size.width || g.dx > 0.3,
    };
  }

  void _collide() {
    _contacts.clear();
    final w = _size.width, hgt = _size.height;
    const m = _margin;
    for (var i = 0; i < bodies.length; i++) {
      final b = bodies[i];
      final r = b.radius, entering = b.entering;
      if (entering != PileEdge.left && b.x - r < m) {
        _contacts.add(_Contact.wall(i, PileEdge.left));
      }
      if (entering != PileEdge.right && b.x + r > w - m) {
        _contacts.add(_Contact.wall(i, PileEdge.right));
      }
      if (entering != PileEdge.bottom && b.y + r > hgt - m) {
        _contacts.add(_Contact.wall(i, PileEdge.bottom));
      }
      if (entering != PileEdge.top && b.y - r < m) {
        _contacts.add(_Contact.wall(i, PileEdge.top));
      }
    }

    // Sweep along x: only bodies that overlap in x can touch.
    final order = List<int>.generate(bodies.length, (i) => i)
      ..sort(
        (p, q) => (bodies[p].x - bodies[p].radius).compareTo(
          bodies[q].x - bodies[q].radius,
        ),
      );
    for (var oi = 0; oi < order.length; oi++) {
      final a = bodies[order[oi]];
      final right = a.x + a.radius + m;
      for (var oj = oi + 1; oj < order.length; oj++) {
        final b = bodies[order[oj]];
        if (b.x - b.radius > right) break;
        final dx = b.x - a.x, dy = b.y - a.y;
        final reach = a.radius + b.radius + m;
        if (dx * dx + dy * dy < reach * reach) {
          final i = order[oi], j = order[oj];
          // Lower index first, so the same pair keeps the same key and normal.
          _contacts.add(i < j ? _Contact.pair(i, j) : _Contact.pair(j, i));
        }
      }
    }
  }
}

/// A contact between body [a] and body [b], or a wall when [b] is -1.
/// The normal points from [a] towards [b] (or into the wall).
class _Contact {
  _Contact.pair(this.a, this.b) : wall = null;
  _Contact.wall(this.a, PileEdge this.wall) : b = -1;

  final int a;
  final int b;
  final PileEdge? wall;

  /// Same pair (or body and wall) gives the same key from step to step.
  int get key => wall == null ? a * 65536 + b : -(a * 4 + wall!.index + 1);

  double nx = 0, ny = 0;

  /// Accumulated impulses of this step.
  double jn = 0, jt = 0;

  /// Target normal speed after the solve: a small bounce when touching, or
  /// "close at most the gap" when not touching yet.
  double bias = 0;

  /// Closing speed when the contact was found.
  double approach = 0;

  /// Space between the two surfaces (negative when they overlap).
  double gap = 0;

  /// False for a fast body that isn't touching yet: it may hit and bounce.
  bool active = true;

  void _normal(List<PileBody> bodies) {
    switch (wall) {
      case PileEdge.left:
        nx = -1;
        ny = 0;
      case PileEdge.right:
        nx = 1;
        ny = 0;
      case PileEdge.bottom:
        nx = 0;
        ny = 1;
      case PileEdge.top:
        nx = 0;
        ny = -1;
      case null:
        final p = bodies[a], q = bodies[b];
        final dx = q.x - p.x, dy = q.y - p.y;
        final d = math.sqrt(dx * dx + dy * dy);
        if (d < 1e-6) {
          nx = 0;
          ny = 1;
        } else {
          nx = dx / d;
          ny = dy / d;
        }
    }
  }

  void prepare(List<PileBody> bodies, double h, Size size) {
    _normal(bodies);
    jn = 0;
    jt = 0;
    gap = -_depth(bodies, size);
    final vn = _normalSpeed(bodies);
    approach = -vn;
    if (gap > 0) {
      bias = -gap / h;
      active = vn > -PileWorld._bounceThreshold;
    } else {
      bias = vn < -PileWorld._bounceThreshold
          ? -PileWorld._restitution * vn
          : 0;
      active = true;
    }
  }

  /// Applies last step's impulses again, as the solver's starting point.
  void warmStart(List<PileBody> bodies, double normal, double tangent) {
    if (!active) return;
    jn = normal * 0.95;
    jt = tangent * 0.95;
    final p = bodies[a];
    final q = b >= 0 ? bodies[b] : null;
    final tx = -ny, ty = nx;
    final px = jn * nx + jt * tx, py = jn * ny + jt * ty;
    p.vx -= px * p.invMass;
    p.vy -= py * p.invMass;
    p.spin -= p.invInertia * p.radius * jt;
    if (q != null) {
      q.vx += px * q.invMass;
      q.vy += py * q.invMass;
      q.spin -= q.invInertia * q.radius * jt;
    }
  }

  /// How far the surfaces overlap (negative: the gap between them).
  double _depth(List<PileBody> bodies, Size size) {
    final p = bodies[a];
    return switch (wall) {
      PileEdge.left => p.radius - p.x,
      PileEdge.right => p.x + p.radius - size.width,
      PileEdge.bottom => p.y + p.radius - size.height,
      PileEdge.top => p.radius - p.y,
      null => () {
        final q = bodies[b];
        final dx = q.x - p.x, dy = q.y - p.y;
        return p.radius + q.radius - math.sqrt(dx * dx + dy * dy);
      }(),
    };
  }

  /// Relative velocity of b against a at the contact point, along the normal.
  double _normalSpeed(List<PileBody> bodies) {
    final (dvx, dvy) = _relativeVelocity(bodies);
    return dvx * nx + dvy * ny;
  }

  (double, double) _relativeVelocity(List<PileBody> bodies) {
    final p = bodies[a];
    // Contact point offsets: rA = n * ra, rB = -n * rb. ω × r = (-ω r.y, ω r.x).
    final rax = nx * p.radius, ray = ny * p.radius;
    final vax = p.vx - p.spin * ray, vay = p.vy + p.spin * rax;
    var vbx = 0.0, vby = 0.0;
    if (b >= 0) {
      final q = bodies[b];
      final rbx = -nx * q.radius, rby = -ny * q.radius;
      vbx = q.vx - q.spin * rby;
      vby = q.vy + q.spin * rbx;
    }
    return (vbx - vax, vby - vay);
  }

  void solveVelocity(List<PileBody> bodies, double friction) {
    if (!active) return;
    final p = bodies[a];
    final q = b >= 0 ? bodies[b] : null;
    final imA = p.invMass, imB = q?.invMass ?? 0;

    // Normal: discs push through their centres, so no turning here.
    final vn = _normalSpeed(bodies);
    var lambda = (bias - vn) / (imA + imB);
    final oldN = jn;
    jn = math.max(oldN + lambda, 0);
    lambda = jn - oldN;
    p.vx -= lambda * nx * imA;
    p.vy -= lambda * ny * imA;
    if (q != null) {
      q.vx += lambda * nx * imB;
      q.vy += lambda * ny * imB;
    }

    // Friction along the tangent; this is what makes tomatoes roll.
    final tx = -ny, ty = nx;
    final (dvx, dvy) = _relativeVelocity(bodies);
    final vt = dvx * tx + dvy * ty;
    final ra = p.radius, rb = q?.radius ?? 0;
    final kt =
        imA +
        p.invInertia * ra * ra +
        (q == null ? 0 : imB + q.invInertia * rb * rb);
    var lt = -vt / kt;
    final maxF = friction * jn;
    final oldT = jt;
    jt = (oldT + lt).clamp(-maxF, maxF);
    lt = jt - oldT;
    p.vx -= lt * tx * imA;
    p.vy -= lt * ty * imA;
    p.spin -= p.invInertia * ra * lt;
    if (q != null) {
      q.vx += lt * tx * imB;
      q.vy += lt * ty * imB;
      q.spin -= q.invInertia * rb * lt;
    }
  }

  void solvePosition(List<PileBody> bodies, Size size) {
    final p = bodies[a];
    if (wall == null) _normal(bodies);
    final depth = _depth(bodies, size);
    if (depth <= PileWorld._slop) return;
    final correction = math.min(
      PileWorld._baumgarte * (depth - PileWorld._slop),
      PileWorld._maxCorrection,
    );
    final q = b >= 0 ? bodies[b] : null;
    final imA = p.invMass, imB = q?.invMass ?? 0;
    final move = correction / (imA + imB);
    p.x -= nx * move * imA;
    p.y -= ny * move * imA;
    if (q != null) {
      q.x += nx * move * imB;
      q.y += ny * move * imB;
    }
  }
}
