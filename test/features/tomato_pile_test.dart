import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pomo/features/pile/pile_world.dart';
import 'package:pomo/features/pile/tilt.dart';
import 'package:pomo/features/pile/tomato_pile.dart';
import 'package:pomo/core/dates.dart';

class FakeTilt implements TiltSource {
  final controller = StreamController<(double, double, double)>.broadcast();
  int listeners = 0;

  /// The screen stays upright, like a phone that does not turn upside down.
  int? rotation = 0;

  @override
  Stream<(double, double, double)> readings() {
    listeners++;
    return controller.stream;
  }

  /// Like an iPad: answers for the old way round just after a turn.
  bool lags = false;

  @override
  Future<int?> screenRotation() async => rotation;

  @override
  bool get rotationLags => lags;
}

List<PileTomato> tomatoes(int count, {int from = 0, bool sad = false}) => [
  for (var i = from; i < from + count; i++)
    PileTomato(id: 't$i', sad: sad, focusedSeconds: 1500),
];

/// The pile as the app shows it (text direction for its label).
Widget pile(
  List<PileTomato> list, {
  bool active = true,
  TiltSource tilt = const NoTilt(),
}) => Directionality(
  textDirection: TextDirection.ltr,
  child: TomatoPile(tomatoes: list, active: active, tilt: tilt),
);

void main() {
  group('tilt', () {
    const g = 9.81;

    test('a phone held upright pulls straight down', () {
      final d = TiltGravity().direction(0, 1, landscape: false);
      expect(d.dx, closeTo(0, 1e-9));
      expect(d.dy, closeTo(1, 1e-9));
    });

    test('a device lying flat pulls straight down', () {
      final gravity = TiltGravity();
      late Offset d;
      for (var i = 0; i < 60; i++) {
        d = gravity.update((0.0, 0.0, g), landscape: false);
      }
      expect(d, const Offset(0, 1));
    });

    test('tilting the right edge down rolls the pile right', () {
      final angle = 30 * math.pi / 180;
      final d = TiltGravity().direction(
        -math.sin(angle),
        math.cos(angle),
        landscape: false,
      );
      expect(d.dx, greaterThan(0.4));
      expect(d.dy, greaterThan(0.6));
      expect(d.distance, closeTo(1, 1e-9));
    });

    test('a screen turned with the device still pulls down the screen', () {
      // Turned a quarter left (right edge up), a quarter right, and upside
      // down, with the picture turned each time.
      expect(
        (TiltGravity()..rotation = 1).direction(1, 0, landscape: true),
        const Offset(0, 1),
      );
      expect(
        (TiltGravity()..rotation = 3).direction(-1, 0, landscape: true),
        const Offset(0, 1),
      );
      expect(
        (TiltGravity()..rotation = 2).direction(0, -1, landscape: false),
        const Offset(0, 1),
      );
    });

    test('a phone held upside down pours the pile to the top', () {
      // The screen did not turn: down in the world is up on the screen.
      final d = (TiltGravity()..rotation = 0).direction(
        0,
        -1,
        landscape: false,
      );
      expect(d, const Offset(0, -1));
    });

    test('on its side, the pile rolls to that side of the screen', () {
      // Portrait screen, device turned a quarter left: its left edge is down.
      final d = (TiltGravity()..rotation = 0).direction(1, 0, landscape: false);
      expect(d, const Offset(-1, 0));
    });

    test('unknown rotation: landscape either way round pulls down', () {
      expect(
        TiltGravity().direction(1, 0, landscape: true).dy,
        closeTo(1, 1e-9),
      );
      expect(
        TiltGravity().direction(-1, 0, landscape: true).dy,
        closeTo(1, 1e-9),
      );
    });

    test('lying almost flat does not flicker', () {
      final gravity = TiltGravity()..rotation = 0;
      expect(gravity.direction(0, 0.05, landscape: false), const Offset(0, 1));
      // A little tilt up the screen is still "flat"…
      expect(gravity.direction(0, -0.2, landscape: false), const Offset(0, 1));
      // …until the device is clearly tilted.
      expect(gravity.direction(0, -0.3, landscape: false), const Offset(0, -1));
    });

    test('readings are smoothed', () {
      final gravity = TiltGravity();
      final d = gravity.update((-g, 0.0, 0.0), landscape: false);
      expect(d.dx, lessThan(0.5), reason: 'one reading moves it only a bit');
    });
  });

  group('room in the pile', () {
    test('a busy week keeps the newest tomatoes that fit', () {
      const size = Size(384, 800);
      final all = tomatoes(200);
      final fit = TomatoPile.fitting(all, size, 0.42);
      expect(fit.length, inInclusiveRange(40, 80));
      expect(fit.last.id, 't199', reason: 'the newest stays');
      expect(fit.first.id, 't${200 - fit.length}');
    });

    test('a quiet week shows every tomato', () {
      final few = tomatoes(5);
      expect(TomatoPile.fitting(few, const Size(384, 800), 0.42), few);
    });

    test('longer sessions make bigger tomatoes', () {
      const short = PileTomato(id: 'a', sad: false, focusedSeconds: 300);
      const usual = PileTomato(id: 'b', sad: false, focusedSeconds: 1500);
      const long = PileTomato(id: 'c', sad: false, focusedSeconds: 3600);
      expect(short.sizeFactor, 0.8);
      expect(usual.sizeFactor, 1.0);
      expect(long.sizeFactor, 1.5);
    });

    test('the week starts on Monday by default', () {
      final thursday = DateTime(2026, 12, 3, 21, 30);
      expect(startOfWeek(thursday), DateTime(2026, 11, 30));
      expect(
        startOfWeek(thursday, firstWeekday: DateTime.sunday),
        DateTime(2026, 11, 29),
      );
      final monday = DateTime(2026, 11, 30, 0, 5);
      expect(startOfWeek(monday), DateTime(2026, 11, 30));
    });
  });

  group('pile widget', () {
    late List<String> haptics;

    setUp(() {
      haptics = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'HapticFeedback.vibrate') {
              haptics.add(call.arguments as String);
            }
            return null;
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    Future<TomatoPileState> show(
      WidgetTester tester,
      List<PileTomato> list, {
      bool active = true,
      TiltSource tilt = const NoTilt(),
    }) async {
      tester.view.physicalSize = const Size(360, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(pile(list, active: active, tilt: tilt));
      return tester.state<TomatoPileState>(find.byType(TomatoPile));
    }

    /// Real frames (one pump is one frame, however long).
    Future<void> frames(WidgetTester tester, int milliseconds) async {
      for (var t = 0; t < milliseconds; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    double deepestOverlap(TomatoPileState state) {
      final b = state.world!.bodies;
      var deepest = 0.0;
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

    testWidgets('the week so far is already piled up, at rest', (tester) async {
      final state = await show(tester, tomatoes(30));
      final world = state.world!;
      expect(world.bodies, hasLength(30));
      expect(deepestOverlap(state), lessThan(1.5));
      for (final b in world.bodies) {
        expect(b.y, greaterThan(700 * 0.4), reason: 'in the bottom part');
      }
      await tester.pump(const Duration(seconds: 3));
      expect(state.ticking, isFalse, reason: 'no frames while nothing moves');
      expect(haptics, isEmpty, reason: 'no ticks for the old tomatoes');
      expect(find.bySemanticsLabel('Tuần này: 30 cà chua'), findsOneWidget);
    });

    testWidgets('a new tomato drops in from the top with a tick', (
      tester,
    ) async {
      final list = tomatoes(5);
      final state = await show(tester, list);
      await tester.pumpWidget(pile([...list, ...tomatoes(1, from: 5)]));
      expect(state.waiting, 1);

      await frames(tester, 50);
      final dropped = state.world!.bodies.last;
      expect(dropped.id, 't5');
      expect(dropped.y, lessThan(0), reason: 'starts above the top');

      await frames(tester, 4000);
      expect(dropped.y, greaterThan(700 - 3 * dropped.radius));
      expect(haptics, ['HapticFeedbackType.lightImpact']);
      expect(state.ticking, isFalse);
    });

    testWidgets('a hidden pile waits, then drops the new tomatoes', (
      tester,
    ) async {
      final list = tomatoes(3);
      final state = await show(tester, list, active: false);
      await tester.pumpWidget(
        pile([...list, ...tomatoes(2, from: 3)], active: false),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(state.world!.bodies, hasLength(3));
      expect(state.ticking, isFalse);

      await tester.pumpWidget(pile([...list, ...tomatoes(2, from: 3)]));
      await frames(tester, 300);
      expect(state.world!.bodies, hasLength(3), reason: 'a moment to show');
      await frames(tester, 500);
      expect(state.world!.bodies, hasLength(5), reason: 'one after another');
      await frames(tester, 4000);
      expect(state.ticking, isFalse);
    });

    testWidgets('a removed tomato pops out of the pile', (tester) async {
      final list = tomatoes(4);
      final state = await show(tester, list);
      await tester.pumpWidget(pile(list.sublist(1)));
      expect(state.world!.bodies.map((b) => b.id), isNot(contains('t0')));
      expect(state.ticking, isTrue, reason: 'the pop animates');
      await frames(tester, 3000);
      expect(state.ticking, isFalse);
    });

    testWidgets('poking the pile moves it', (tester) async {
      final state = await show(tester, tomatoes(12));
      final body = state.world!.bodies.first;
      final before = Offset(body.x, body.y);
      await tester.tapAt(Offset(body.x - 8, body.y));
      await frames(tester, 50);
      expect(Offset(body.x, body.y), isNot(before));
      await frames(tester, 4000);
      expect(state.ticking, isFalse);
    });

    testWidgets('tilt is read only while the pile shows', (tester) async {
      final tilt = FakeTilt();
      addTearDown(tilt.controller.close);
      final state = await show(tester, tomatoes(6), tilt: tilt);
      expect(tilt.controller.hasListener, isTrue);

      final xs = state.world!.bodies.map((b) => b.x).toList();
      final before = xs.reduce((a, b) => a + b) / xs.length;
      for (var i = 0; i < 40; i++) {
        tilt.controller.add((-6.0, 7.0, 3.0)); // right edge down
        await tester.pump(const Duration(milliseconds: 20));
      }
      await frames(tester, 3000);
      final after =
          state.world!.bodies.map((b) => b.x).reduce((a, b) => a + b) / 6;
      expect(after, greaterThan(before + 20));

      await tester.pumpWidget(pile(tomatoes(6), active: false, tilt: tilt));
      expect(tilt.controller.hasListener, isFalse);
    });

    testWidgets('an iPad turned to portrait keeps the pile at the bottom', (
      tester,
    ) async {
      // Landscape, turned a quarter left: the world's down is the device's
      // right edge (x). The iPad answers for the old way round for a while.
      final tilt = FakeTilt()
        ..rotation = 1
        ..lags = true;
      addTearDown(tilt.controller.close);
      tester.view.physicalSize = const Size(1180, 820);
      tester.view.display.size = const Size(1180, 820);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(pile(tomatoes(12), tilt: tilt));
      final state = tester.state<TomatoPileState>(find.byType(TomatoPile));
      Future<void> hold((double, double, double) reading, int ms) async {
        for (var t = 0; t < ms; t += 20) {
          tilt.controller.add(reading);
          await tester.pump(const Duration(milliseconds: 20));
        }
      }

      await hold((9.81, 0.0, 0.0), 1500);
      final world = state.world!;
      for (final b in world.bodies) {
        expect(b.y, greaterThan(820 * 0.5), reason: 'resting on the floor');
      }

      // Turned upright: before the picture turns the pile rolls to the side
      // that is now down (the right edge).
      await hold((0.0, 9.81, 0.0), 3000);
      double mean(double Function(PileBody b) of) =>
          world.bodies.map(of).reduce((a, b) => a + b) / world.bodies.length;
      expect(mean((b) => b.x), greaterThan(1180 * 0.7), reason: 'rolled right');

      // The picture turns (portrait); the system still says 1.
      tester.view.physicalSize = const Size(820, 1180);
      await hold((0.0, 9.81, 0.0), 60);
      expect(world.size, const Size(820, 1180));
      expect(world.gravityDirection.dy, closeTo(1, 0.01));
      // The right edge became the bottom.
      expect(mean((b) => b.y), greaterThan(1180 * 0.7));
      for (final b in world.bodies) {
        expect(b.y, greaterThan(1180 * 0.45));
      }
      final before = [for (final b in world.bodies) Offset(b.x, b.y)];
      await hold((0.0, 9.81, 0.0), 1000);

      // Barely moves: it was already at the bottom.
      for (final (i, b) in world.bodies.indexed) {
        expect((Offset(b.x, b.y) - before[i]).distance, lessThan(40));
      }

      // The system catches up: nothing changes.
      tilt.rotation = 0;
      await hold((0.0, 9.81, 0.0), 600);
      expect(world.gravityDirection.dy, closeTo(1, 0.01));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a phone turned keeps its pile where it lies', (tester) async {
      // Android answers at once.
      final tilt = FakeTilt();
      addTearDown(tilt.controller.close);
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(pile(tomatoes(8), tilt: tilt));
      final state = tester.state<TomatoPileState>(find.byType(TomatoPile));
      for (var t = 0; t < 1000; t += 20) {
        tilt.controller.add((0.0, 9.81, 0.0));
        await tester.pump(const Duration(milliseconds: 20));
      }
      final world = state.world!;
      // Turned a quarter left: the pile at the bottom is now on the right.
      tilt.rotation = 1;
      tester.view.physicalSize = const Size(800, 400);
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump(const Duration(milliseconds: 20));
      expect(world.size, const Size(800, 400));
      for (final b in world.bodies) {
        expect(b.x, greaterThan(800 * 0.6), reason: 'on the right side');
      }
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('held upside down, the pile pours to the top', (tester) async {
      final tilt = FakeTilt(); // the screen does not turn
      addTearDown(tilt.controller.close);
      final state = await show(tester, tomatoes(8), tilt: tilt);
      for (var i = 0; i < 40; i++) {
        tilt.controller.add((0.0, -9.6, 1.0));
        await tester.pump(const Duration(milliseconds: 20));
      }
      await frames(tester, 3000);
      final world = state.world!;
      expect(world.gravityDirection, const Offset(0, -1));
      for (final b in world.bodies) {
        expect(b.y, lessThan(world.size.height / 2));
      }

      // A new tomato comes in from the bottom edge and falls up.
      await tester.pumpWidget(pile(tomatoes(9), tilt: tilt));
      await frames(tester, 2500);
      final added = world.bodies.firstWhere((b) => b.id == 't8');
      expect(added.inside, isTrue);
      expect(added.y, lessThan(world.size.height / 2));
    });
  });
}
