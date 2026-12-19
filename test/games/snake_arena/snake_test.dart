import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/arcade/snake_arena/src/core/constants/game_constants.dart';
import 'package:offline_games_platform/games/arcade/snake_arena/src/data/skins.dart';
import 'package:offline_games_platform/games/arcade/snake_arena/src/game/entities/snake.dart';

Snake snake({double mass = GameConstants.startMass, double angle = 0}) => Snake(
  id: 1,
  name: 't',
  skin: kSkins.first,
  isPlayer: true,
  x: 0,
  y: 0,
  angle: angle,
  mass: mass,
);

void main() {
  group('Snake movement', () {
    test('moves continuously along its heading at base speed', () {
      final s = snake();
      s.update(0.5, null);
      expect(s.headX, closeTo(GameConstants.baseSpeed * 0.5, 0.01));
      expect(s.headY, closeTo(0, 0.01));
    });

    test('turns toward the target angle no faster than its turn rate', () {
      final s = snake()..targetAngle = math.pi / 2;
      final rate = s.turnRate;
      s.update(0.1, null);
      expect(s.angle, closeTo(rate * 0.1, 1e-9));
      for (var i = 0; i < 60; i++) {
        s.update(1 / 60, null);
      }
      expect(s.angle, closeTo(math.pi / 2, 1e-6));
    });

    test('turns the short way across ±π', () {
      final s = snake(angle: math.pi - 0.1)..targetAngle = -math.pi + 0.1;
      s.update(0.01, null);
      // Short way is +0.2 rad through π, so the angle wraps to the negative side or grows.
      expect(s.angle > math.pi - 0.1 || s.angle < -math.pi + 0.2, isTrue);
    });

    test('body follows the head at a fixed spacing (smooth rope)', () {
      final s = snake();
      s.targetAngle = 1.2;
      for (var i = 0; i < 120; i++) {
        s.update(1 / 60, null);
      }
      for (var i = 1; i < s.count; i++) {
        final d = math.sqrt(
          math.pow(s.xs[i] - s.xs[i - 1], 2) +
              math.pow(s.ys[i] - s.ys[i - 1], 2),
        );
        expect(d, lessThanOrEqualTo(s.spacing + 1e-6));
      }
    });
  });

  group('Growth and boost', () {
    test('gaining mass grows length one segment per frame, smoothly', () {
      final s = snake();
      final start = s.count;
      s.addMass(50);
      s.update(1 / 60, null);
      expect(s.count, start + 1);
      for (var i = 0; i < 120; i++) {
        s.update(1 / 60, null);
      }
      expect(s.count, GameConstants.segmentsForMass(s.mass));
      expect(
        s.radius,
        greaterThan(GameConstants.radiusForMass(GameConstants.startMass)),
      );
    });

    test('boost is faster and spends mass, dropping it as food', () {
      final s = snake(mass: 60)..wantsBoost = true;
      var dropped = 0.0;
      for (var i = 0; i < 60; i++) {
        s.update(1 / 60, (sn, x, y, v) => dropped += v);
      }
      expect(s.boosting, isTrue);
      expect(s.mass, closeTo(60 - GameConstants.boostMassPerSecond, 0.01));
      expect(dropped, greaterThan(0));
      expect(s.boostSeconds, closeTo(1, 0.02));
      final x = s.headX;
      s.update(0.1, null);
      expect(s.headX - x, closeTo(GameConstants.boostSpeed * 0.1, 1));
    });

    test('cannot boost below the minimum mass', () {
      final s = snake()..wantsBoost = true;
      s.update(1 / 60, null);
      expect(s.boosting, isFalse);
      expect(s.mass, GameConstants.startMass);
    });

    test('shrinks when mass drops', () {
      final s = snake(mass: 200);
      final long = s.count;
      s.mass = 20;
      for (var i = 0; i < 200; i++) {
        s.update(1 / 60, null);
      }
      expect(s.count, lessThan(long));
      expect(s.count, GameConstants.segmentsForMass(20));
    });
  });
}
