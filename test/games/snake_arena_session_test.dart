import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/games/arcade/snake_arena/snake_arena_module.dart';
import 'package:offline_games_platform/games/arcade/snake_arena/src/models/game_mode.dart'
    as arena;

SnakeArenaSession _session({int variant = 0}) => SnakeArenaSession(
  GameLaunch(
    difficulty: Difficulty.medium,
    variant: variant,
    hapticsEnabled: false,
  ),
)..seed = 3;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('variants map to arena modes', () {
    expect(_session().mode, arena.GameMode.classic);
    expect(_session(variant: 1).mode, arena.GameMode.timeChallenge);
    expect(_session(variant: 4).mode, arena.GameMode.practice);
  });

  test('simulation advances, pause freezes it, nothing is saved', () {
    final s = _session();
    final c = s.controller.value!;
    c.step(1 / 60);
    final t0 = c.world.time;
    for (var i = 0; i < 60; i++) {
      c.step(1 / 60);
    }
    expect(c.world.time, greaterThan(t0));
    s.pause();
    final t1 = c.world.time;
    c.step(1 / 60);
    expect(c.world.time, t1);
    s.resume();
    expect(s.saveState(), isNull);
    s.dispose();
  });

  test(
    'ending a round reports a score and restart builds a fresh world',
    () async {
      final s = _session(variant: 1);
      final events = <GameEvent>[];
      s.events.listen(events.add);
      final c = s.controller.value!;
      for (var i = 0; i < 120; i++) {
        c.step(1 / 60);
      }
      c.world.endNow();
      c.step(0);
      await Future<void>.delayed(Duration.zero);
      final done = events.whereType<GameCompleted>().single;
      expect(done.title, "Time's up");
      expect(events.whereType<ScoreUpdated>().single.score, done.score);
      s.restart();
      await Future<void>.delayed(Duration.zero);
      expect(s.controller.value, isNot(same(c)));
      expect(s.controller.value!.world.isOver, isFalse);
      s.dispose();
    },
  );

  testWidgets('arena renders and runs in portrait and landscape', (
    tester,
  ) async {
    for (final size in const [Size(390, 700), Size(844, 390)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      final s = _session();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Builder(builder: s.buildView)),
        ),
      );
      // The sprite atlas is built asynchronously with real image work.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pump();
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(find.byType(CustomPaint), findsWidgets);
      expect(s.controller.value!.world.time, greaterThan(0));
      expect(tester.takeException(), isNull);
      s.dispose();
      await tester.pumpWidget(const SizedBox());
    }
    tester.view.reset();
  });
}
