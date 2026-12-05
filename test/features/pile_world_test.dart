import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:pomo/features/pile/pile_world.dart';

void main() {
  const size = Size(360, 700);

  /// [count] tomatoes in loose rows above the floor, a little jittered.
  PileWorld pileOf(int count, {int seed = 1, double radius = 22}) {
    final random = math.Random(seed);
    final world = PileWorld(size: size);
    final perRow = (size.width / (radius * 2.2)).floor();
    for (var i = 0; i < count; i++) {
      final row = i ~/ perRow, col = i % perRow;
      world.add(
        PileBody(
          id: '$i',
          radius: radius * (0.8 + random.nextDouble() * 0.5),
          x: radius * 1.2 + col * radius * 2.2 + random.nextDouble() * 4,
          y: size.height - radius * 1.2 - row * radius * 2.4,
        ),
      );
    }
    return world;
  }

  double deepestOverlap(PileWorld world) {
    var deepest = 0.0;
    final b = world.bodies;
    for (var i = 0; i < b.length; i++) {
      for (var j = i + 1; j < b.length; j++) {
        final d = math.sqrt(
          math.pow(b[i].x - b[j].x, 2) + math.pow(b[i].y - b[j].y, 2),
        );
        deepest = math.max(deepest, b[i].radius + b[j].radius - d);
      }
    }
    return deepest;
  }

  void expectInside(PileWorld world, {double tolerance = 1.5}) {
    for (final b in world.bodies) {
      expect(b.x, greaterThanOrEqualTo(b.radius - tolerance), reason: b.id);
      expect(
        b.x,
        lessThanOrEqualTo(size.width - b.radius + tolerance),
        reason: b.id,
      );
      expect(
        b.y,
        lessThanOrEqualTo(size.height - b.radius + tolerance),
        reason: b.id,
      );
    }
  }

  test('a dropped tomato lands on the floor and goes to sleep', () {
    final world = PileWorld(size: size)
      ..add(PileBody(id: 'a', radius: 22, x: 180, y: -22));
    var landings = 0;
    world.onLanding = (_) => landings++;

    var t = 0.0;
    while (!world.isAsleep && t < 5) {
      world.step(1 / 60);
      t += 1 / 60;
    }
    final b = world.bodies.single;
    expect(world.isAsleep, isTrue);
    expect(t, lessThan(3), reason: 'settles quickly');
    expect(b.y, closeTo(size.height - 22, 1.0));
    expect(b.x, closeTo(180, 1.0), reason: 'a straight drop stays put');
    expect(landings, 1);
  });

  test('a pile of 40 settles without overlaps or escapes', () {
    final world = pileOf(40)..settle(maxSeconds: 10);
    expect(world.isAsleep, isTrue);
    expect(deepestOverlap(world), lessThan(1.5));
    expectInside(world);
  });

  test('a busy week (60 tomatoes) still comes to rest', () {
    final world = pileOf(60, seed: 3)..settle(maxSeconds: 12);
    expect(world.isAsleep, isTrue);
    expect(deepestOverlap(world), lessThan(1.5));
    expectInside(world);
  });

  test('the drop through a phone screen takes about 0.7 s', () {
    final world = PileWorld(size: size)
      ..add(PileBody(id: 'a', radius: 22, x: 180, y: -22));
    var t = 0.0;
    while (world.bodies.single.y < size.height - 30) {
      world.step(1 / 60);
      t += 1 / 60;
    }
    expect(t, inInclusiveRange(0.6, 0.9));
  });

  test('tilting the phone rolls the pile to the low side', () {
    final world = pileOf(6)..settle();
    final before =
        world.bodies.fold<double>(0, (s, b) => s + b.x) / world.bodies.length;

    world.gravityDirection = const Offset(0.8, 0.6);
    expect(world.isAsleep, isFalse, reason: 'a new direction wakes it');
    world.settle(maxSeconds: 10);
    final after =
        world.bodies.fold<double>(0, (s, b) => s + b.x) / world.bodies.length;

    expect(after, greaterThan(before + 50));
    expect(world.bodies.any((b) => b.angle != 0), isTrue, reason: 'rolled');
    expectInside(world);
    expect(deepestOverlap(world), lessThan(1.5));
  });

  test('a tiny wobble of the phone does not wake the pile', () {
    final world = pileOf(10)..settle();
    world.gravityDirection = const Offset(0.004, 1);
    expect(world.isAsleep, isTrue);
  });

  test('a rolling tomato comes to rest', () {
    final world = PileWorld(size: size)
      ..add(PileBody(id: 'a', radius: 22, x: 60, y: size.height - 22, vx: 500));
    world.settle(maxSeconds: 8);
    final b = world.bodies.single;
    expect(world.isAsleep, isTrue);
    expect(b.angle, isNot(0), reason: 'it rolled rather than slid');
    expectInside(world);
  });

  test('poking the pile wakes it and pushes tomatoes away', () {
    final world = pileOf(12)..settle();
    final target = world.bodies.first;
    final x0 = target.x;
    final moved = world.poke(Offset(target.x - 10, target.y));
    expect(moved, greaterThan(0));
    expect(world.isAsleep, isFalse);
    world.step(1 / 60);
    expect(target.x, greaterThan(x0));
    world.settle();
    expectInside(world);
  });

  test('a smaller window keeps every tomato inside', () {
    final world = pileOf(15)..settle();
    world.size = const Size(240, 700);
    world.settle(maxSeconds: 10);
    for (final b in world.bodies) {
      expect(b.x, lessThanOrEqualTo(240 - b.radius + 1.5));
    }
  });

  test('tomatoes dropped from above stay in once inside', () {
    final world = PileWorld(size: const Size(200, 300));
    for (var i = 0; i < 8; i++) {
      world.add(
        PileBody(id: '$i', radius: 20, x: 30.0 + i * 20, y: -30.0 - i * 45),
      );
    }
    world.settle(maxSeconds: 10);
    for (final b in world.bodies) {
      expect(b.inside, isTrue);
      expect(b.y, greaterThan(0));
    }
  });

  test('upside down, the pile falls to the top and stays in', () {
    final world = pileOf(20)..settle();
    world.gravityDirection = const Offset(0, -1);
    world.settle(maxSeconds: 10);
    for (final b in world.bodies) {
      expect(b.y, greaterThanOrEqualTo(b.radius - 1.5));
      expect(b.y, lessThan(size.height / 2), reason: 'piled at the top');
    }
  });

  test('a tomato dropped in from below comes in and stays', () {
    final world = PileWorld(size: const Size(200, 300))
      ..gravityDirection = const Offset(0, -1);
    world.add(PileBody(id: 'a', radius: 20, x: 100, y: 330));
    final a = world.bodies.single;
    expect(a.entering, PileEdge.bottom);
    world.settle(maxSeconds: 5);
    expect(a.inside, isTrue);
    expect(a.y, closeTo(20, 1.5));
  });

  test('a turned screen keeps every tomato where it lies', () {
    final world = PileWorld(size: const Size(700, 360));
    for (var i = 0; i < 12; i++) {
      world.add(
        PileBody(id: '$i', radius: 22, x: 30 + i * 50.0, y: 360 - 30.0),
      );
    }
    world.settle();
    // The picture turns a quarter right (3 quarter turns left); the world's
    // down turns with it, so on the new screen it points left.
    world.turn(3, const Size(360, 700));
    world.gravityDirection = const Offset(-1, 0);
    for (final b in world.bodies) {
      expect(b.x, lessThan(60), reason: 'the floor is now the left side');
    }
    final before = [for (final b in world.bodies) (b.x, b.y)];
    world.step(0.5);
    for (final (i, b) in world.bodies.indexed) {
      expect((b.x - before[i].$1).abs(), lessThan(3));
      expect((b.y - before[i].$2).abs(), lessThan(3));
    }
    expect(deepestOverlap(world), lessThan(1.5));

    // Turning back and forth gives the same places.
    world.turn(1, const Size(700, 360));
    world.turn(3, const Size(360, 700));
    for (final (i, b) in world.bodies.indexed) {
      expect(b.x, closeTo(before[i].$1, 1e-6));
      expect(b.y, closeTo(before[i].$2, 1e-6));
    }
  });

  test('the same start gives the same pile', () {
    final a = pileOf(25, seed: 7)..settle();
    final b = pileOf(25, seed: 7)..settle();
    for (var i = 0; i < a.bodies.length; i++) {
      expect(a.bodies[i].x, b.bodies[i].x);
      expect(a.bodies[i].y, b.bodies[i].y);
    }
  });
}
