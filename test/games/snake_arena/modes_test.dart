import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/arcade/snake_arena/src/game/engine/game_world.dart';
import 'package:offline_games_platform/games/arcade/snake_arena/src/game/systems/mode_rules.dart';
import 'package:offline_games_platform/games/arcade/snake_arena/src/models/game_mode.dart';

import 'helpers.dart';

void killPlayer(GameWorld w) {
  w.player.shield = 0;
  w.killSnake(w.player, null);
}

void main() {
  test('Classic: one life — death ends the game after the death animation', () {
    final w = makeWorld(3);
    killPlayer(w);
    expect(w.isOver, isFalse);
    run(w, 2);
    expect(w.isOver, isTrue);
    expect(w.endedByDeath, isTrue);
  });

  test(
    'Time Challenge: ends at the time limit; crashing respawns and costs 5 s',
    () {
      final w = makeWorld(3, mode: GameMode.timeChallenge);
      expect(w.timeLeft, 60);
      killPlayer(w);
      expect(w.timeLeft, closeTo(55, 1e-9));
      run(w, 2.5, shieldPlayer: false);
      expect(w.player.alive, isTrue, reason: 'respawned');
      run(w, 60, shieldPlayer: true);
      expect(w.isOver, isTrue);
      expect(w.timeLeft, 0);
    },
  );

  test('Survival: waves arrive and grow, survival earns points', () {
    final w = makeWorld(null, mode: GameMode.survival);
    expect(w.wave, 1);
    for (final s in w.snakes.where((s) => !s.isPlayer).toList()) {
      w.killSnake(s, null);
    }
    w.snakes.removeWhere((s) => !s.alive && !s.isPlayer);
    run(w, 0.1, shieldPlayer: true);
    expect(w.wave, 2);
    run(w, 3, shieldPlayer: true);
    expect(w.score, greaterThan(0));
  });

  test('Survival waves get harder', () {
    final r = ModeRules.of(GameMode.survival, Difficulty.normal);
    expect(r.waves, isTrue);
    final w = makeWorld(4, mode: GameMode.survival);
    final t1 = w.currentTier;
    w.wave = 5;
    expect(w.currentTier, greaterThan(t1));
  });

  test('Endless: more and smarter opponents each minute', () {
    final w = makeWorld(0, mode: GameMode.endless);
    final r = ModeRules.of(GameMode.endless, Difficulty.normal);
    expect(r.escalates, isTrue);
    final w2 = GameWorldFactory.endless();
    final tier0 = w2.currentTier;
    final target0 = w2.targetAiCount;
    run(w2, 125, shieldPlayer: true);
    expect(w2.level, 2);
    expect(w2.targetAiCount, greaterThan(target0));
    expect(w2.currentTier, greaterThan(tier0));
    expect(w.rules.mode, GameMode.endless);
  });

  test(
    'Practice: soft walls push back, death respawns, never ends by itself',
    () {
      final w = makeWorld(2, mode: GameMode.practice);
      w.player.shield = 0;
      w.player.xs[0] = w.arenaRadius - 20;
      w.player.angle = 0;
      w.player.targetAngle = 0;
      run(w, 1);
      expect(w.player.alive, isTrue);
      killPlayer(w);
      run(w, 2);
      expect(w.player.alive, isTrue);
      expect(w.isOver, isFalse);
      w.endNow();
      expect(w.isOver, isTrue);
      expect(GameMode.practice.countsForBest, isFalse);
    },
  );
}

abstract final class GameWorldFactory {
  static GameWorld endless() => makeWorld(null, mode: GameMode.endless);
}
