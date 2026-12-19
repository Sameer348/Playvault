import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/arcade/snake_arena/src/game/collision/spatial_grid.dart';

import 'helpers.dart';

void main() {
  group('SpatialGrid', () {
    test('radius query finds exactly what brute force finds', () {
      final rng = math.Random(4);
      const n = 3000;
      final xs = Float64List(n), ys = Float64List(n);
      for (var i = 0; i < n; i++) {
        xs[i] = (rng.nextDouble() * 2 - 1) * 2500;
        ys[i] = (rng.nextDouble() * 2 - 1) * 2500;
      }
      final g = SpatialGrid(extent: 2600, cellSize: 100)..build(xs, ys, n);
      final buf = QueryBuffer();
      for (var q = 0; q < 50; q++) {
        final qx = (rng.nextDouble() * 2 - 1) * 2500,
            qy = (rng.nextDouble() * 2 - 1) * 2500;
        const r = 180.0;
        final count = g.query(qx, qy, r, buf);
        final found = <int>{
          for (var k = 0; k < count; k++)
            if ((xs[buf.data[k]] - qx) * (xs[buf.data[k]] - qx) +
                    (ys[buf.data[k]] - qy) * (ys[buf.data[k]] - qy) <=
                r * r)
              buf.data[k],
        };
        final brute = <int>{
          for (var i = 0; i < n; i++)
            if ((xs[i] - qx) * (xs[i] - qx) + (ys[i] - qy) * (ys[i] - qy) <=
                r * r)
              i,
        };
        expect(found, brute);
        expect(
          count,
          lessThan(n ~/ 5),
          reason: 'query must not scan everything',
        );
      }
    });
  });

  group('World collisions', () {
    test('head hitting another body kills the attacker, credits the owner, drops food', () {
      final w = makeWorld(0, foodTarget: 0);
      w.player.shield = 0;
      // A wall-like rival lying vertically right in front of the player.
      final rival = w.spawnAi(x: 120, y: 400, angle: math.pi / 2, mass: 200)
        ..brain = null
        ..shield = 0;
      w.player.targetAngle = 0;
      w.player.angle = 0;
      final foodBefore = w.food.count;
      final playerMass = w.player.mass;
      var t = 0.0;
      while (w.player.alive && t < 2) {
        rival.targetAngle = math.pi / 2;
        w.update(1 / 60);
        t += 1 / 60;
      }
      expect(w.player.alive, isFalse);
      expect(w.lastKilledBy, rival.name);
      expect(rival.kills, 1);
      expect(w.food.count, greaterThan(foodBefore));
      // About 80% of the mass is scattered as food.
      var v = 0.0;
      for (var i = 0; i < w.food.count; i++) {
        v += w.food.value[i];
      }
      expect(v, greaterThan(playerMass * 0.5));
    });

    test('player eliminating a rival scores a kill', () {
      final w = makeWorld(0, foodTarget: 0);
      w.player.shield = 0;
      w.player.mass = 120;
      final rival = w.spawnAi(x: -300, y: -150, angle: 0, mass: 15)
        ..brain = null
        ..shield = 0;
      // Lay the player's body across the rival's path.
      w.player.angle = -math.pi / 2;
      w.player.targetAngle = -math.pi / 2;
      run(w, 0.5);
      final scoreBefore = w.score;
      var t = 0.0;
      while (rival.alive && t < 4) {
        rival.targetAngle = 0;
        w.player.shield = 0;
        w.update(1 / 60);
        t += 1 / 60;
      }
      expect(rival.alive, isFalse);
      expect(w.kills, 1);
      expect(w.score, greaterThanOrEqualTo(scoreBefore + 100));
    });

    test('head-on collision: the smaller snake loses', () {
      final w = makeWorld(0, foodTarget: 0);
      final big = w.spawnAi(x: -150, y: 0, angle: 0, mass: 150)
        ..brain = null
        ..shield = 0;
      final small = w.spawnAi(x: 150, y: 0, angle: math.pi, mass: 20)
        ..brain = null
        ..shield = 0;
      w.player.shield = 99;
      var t = 0.0;
      while (big.alive && small.alive && t < 2) {
        big.targetAngle = 0;
        small.targetAngle = math.pi;
        w.update(1 / 60);
        t += 1 / 60;
      }
      expect(small.alive, isFalse);
      expect(big.alive, isTrue);
    });

    test('spawn shield makes a snake immune and passable', () {
      final w = makeWorld(0, foodTarget: 0);
      final rival = w.spawnAi(x: 120, y: 400, angle: math.pi / 2, mass: 200)
        ..brain = null;
      w.player.angle = 0;
      w.player.targetAngle = 0;
      for (var i = 0; i < 60; i++) {
        w.player.shield = 1;
        rival.targetAngle = math.pi / 2;
        w.update(1 / 60);
      }
      expect(w.player.alive, isTrue);
    });

    test('hitting the arena wall is fatal in Classic', () {
      final w = makeWorld(0, foodTarget: 0);
      w.player.shield = 0;
      w.player.xs[0] = w.arenaRadius - 30;
      w.player.angle = 0;
      w.player.targetAngle = 0;
      run(w, 1);
      expect(w.player.alive, isFalse);
      expect(w.lastDeathByWall, isTrue);
    });
  });
}
