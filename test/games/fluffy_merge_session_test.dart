import 'package:flame/components.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/games/arcade/fluffy_merge/fluffy_merge_module.dart';
import 'package:offline_games_platform/games/arcade/fluffy_merge/src/core/constants/game_constants.dart';
import 'package:offline_games_platform/games/arcade/fluffy_merge/src/game/fluffy_game.dart';
import 'package:offline_games_platform/games/arcade/fluffy_merge/src/game/models/power_up.dart';

FluffyMergeSession _session([Map<String, dynamic>? saved]) =>
    FluffyMergeSession(
      GameLaunch(
        difficulty: Difficulty.medium,
        savedState: saved,
        hapticsEnabled: false,
      ),
    );

Future<void> _run(FluffyGame game, double seconds) async {
  for (var t = 0.0; t < seconds; t += 1 / 60) {
    game.update(1 / 60);
    await game.ready();
  }
}

/// Loads the session's own game (native physics world included).
Future<FluffyGame> _load(FluffyMergeSession s) async {
  final g = await initializeGame(() => s.g);
  g.onGameResize(Vector2(300, 420));
  await g.ready();
  return g;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('new players get one of each power-up; saved counts come back', () {
    final s = _session();
    for (final p in PowerUp.values) {
      expect(s.powerUpCount(p), 1);
    }
    final again = _session({
      'best': 900,
      'powerUps': {'pop': 3, 'sweep': 0, 'grow': 2, 'shake': 5},
    });
    expect(again.powerUpCount(PowerUp.pop), 3);
    expect(again.powerUpCount(PowerUp.sweep), 0);
    final sweep = again.actions.firstWhere((a) => a.id == 'sweep');
    expect(sweep.enabled.value, isFalse);
    expect(again.actions.firstWhere((a) => a.id == 'pop').badge.value, 3);
  });

  test('drops land in the jar; shake and grow use up power-ups', () async {
    final s = _session()..seed = 4;
    s.restart(); // picks up the seed
    final g = await _load(s);
    try {
      for (final x in [60.0, 150.0, 240.0]) {
        await _run(g, GameConstants.dropCooldown + 0.05);
        s.release(x);
        await g.ready();
      }
      await _run(g, 1.5);
      expect(g.creatures, isNotEmpty);

      s.actions.firstWhere((a) => a.id == 'shake').onPressed();
      expect(s.powerUpCount(PowerUp.shake), 0);

      // Grow: arm the tool, then tap a creature.
      final grow = s.actions.firstWhere((a) => a.id == 'grow');
      grow.onPressed();
      expect(s.picking, PowerUp.grow);
      expect(grow.active.value, isTrue);
      final target = g.creatures.first;
      final before = target.spec.level;
      final ppu = g.pixelsPerUnit;
      s.pick(Offset(target.x * ppu, target.y * ppu));
      await g.ready();
      expect(s.picking, isNull);
      expect(grow.active.value, isFalse);
      expect(s.powerUpCount(PowerUp.grow), 0);
      expect(g.creatures.map((c) => c.spec.level), contains(before + 1));
    } finally {
      s.dispose();
    }
  });

  test('a full jar ends the run with a score', () async {
    final s = _session()..seed = 2;
    s.restart();
    final events = <GameEvent>[];
    s.events.listen(events.add);
    final g = await _load(s);
    try {
      // Keep dropping in one spot until the pile overflows.
      for (
        var i = 0;
        i < 400 && events.whereType<GameCompleted>().isEmpty;
        i++
      ) {
        await _run(g, GameConstants.dropCooldown + 0.05);
        s.release(150);
      }
      await Future<void>.delayed(Duration.zero);
      final done = events.whereType<GameCompleted>().single;
      expect(done.score, g.scoring.score.value);
      expect(events.whereType<ScoreUpdated>().single.score, done.score);
      expect(s.saveState()!['best'], done.score);
    } finally {
      s.dispose();
    }
  });

  testWidgets('jar view loads, and a tap drops a puff', (tester) async {
    for (final size in const [Size(390, 640), Size(820, 380)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      final s = _session();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Builder(builder: s.buildView)),
        ),
      );
      await tester.runAsync(() async {
        for (var i = 0; i < 20 && !s.g.isLoaded; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      });
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(s.g.isLoaded, isTrue);
      await tester.tap(find.byType(Listener).last);
      await tester.pump(const Duration(milliseconds: 16));
      expect(s.g.drops.value, 1);
      expect(tester.takeException(), isNull);
      s.dispose();
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    }
    tester.view.reset();
  });
}
