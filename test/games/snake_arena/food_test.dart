import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/arcade/snake_arena/src/core/constants/game_constants.dart';
import 'package:offline_games_platform/games/arcade/snake_arena/src/game/entities/food_field.dart';

import 'helpers.dart';

void main() {
  test('eating an orb grows the snake and scores points', () {
    final w = makeWorld(0, foodTarget: 0);
    w.player.angle = 0;
    w.player.targetAngle = 0;
    w.food.spawn(w.player.headX + 60, w.player.headY, 2, 0xFFFFFFFF, 0);
    final mass = w.player.mass;
    run(w, 0.5);
    expect(w.foodEaten, 1);
    expect(w.player.mass, closeTo(mass + 2, 1e-9));
    expect(w.score, 2 * GameConstants.pointsPerFood);
  });

  test('nearby orbs are magnetically pulled toward the head', () {
    final w = makeWorld(0, foodTarget: 0);
    w.player.angle = 0;
    w.player.targetAngle = 0;
    final r = w.player.radius;
    // Beside the head, inside the magnet range but outside eating range.
    w.food.spawn(w.player.headX, w.player.headY + r * 2.4, 1, 0xFFFFFFFF, 0);
    final y0 = w.food.y[0];
    w.update(1 / 60);
    expect(w.food.y[0], lessThan(y0));
  });

  test('food is replenished toward the target count', () {
    final w = makeWorld(0, foodTarget: 300);
    for (var i = 0; i < w.food.count; i++) {
      w.food.markEaten(i);
    }
    w.food.compact();
    expect(w.food.count, 0);
    run(w, 2, shieldPlayer: true);
    expect(w.food.count, greaterThan(300 - 10));
  });

  test('FoodField compaction keeps survivors and their data', () {
    final f = FoodField(10);
    for (var i = 0; i < 5; i++) {
      f.spawn(i.toDouble(), 0, i + 1.0, i, 0);
    }
    f.markEaten(1);
    f.markEaten(3);
    f.compact();
    expect(f.count, 3);
    expect([f.x[0], f.x[1], f.x[2]], [0, 2, 4]);
    expect([f.value[0], f.value[1], f.value[2]], [1, 3, 5]);
  });

  test('pool refuses to overflow', () {
    final f = FoodField(2);
    expect(f.spawn(0, 0, 1, 0, 0), isTrue);
    expect(f.spawn(0, 0, 1, 0, 0), isTrue);
    expect(f.spawn(0, 0, 1, 0, 0), isFalse);
  });
}
