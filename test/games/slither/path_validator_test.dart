import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/arrow/slither_out/logic/collision_detector.dart';
import 'package:offline_games_platform/games/arrow/slither_out/logic/path_validator.dart';
import 'package:offline_games_platform/games/arrow/slither_out/logic/snake_model.dart';

import 'helpers.dart';

CollisionDetector _board(
  int w,
  int h,
  List<SnakeModel> s, [
  Set<GridPos> walls = const {},
]) => CollisionDetector(width: w, height: h, walls: walls, snakes: s);

void main() {
  group('PathValidator.escapeRoute', () {
    test('runs from just ahead of the head to the edge, in each direction', () {
      final up = snake(0, [
        [2, 3],
        [2, 4],
      ], Direction.up);
      expect(PathValidator.escapeRoute(up, 5, 6), [
        const GridPos(2, 2),
        const GridPos(2, 1),
        const GridPos(2, 0),
      ]);
      final left = snake(0, [
        [1, 0],
        [2, 0],
      ], Direction.left);
      expect(PathValidator.escapeRoute(left, 5, 6), [const GridPos(0, 0)]);
      final right = snake(0, [
        [4, 0],
        [3, 0],
      ], Direction.right);
      expect(PathValidator.escapeRoute(right, 5, 6), isEmpty);
      final down = snake(0, [
        [0, 4],
        [0, 3],
      ], Direction.down);
      expect(PathValidator.escapeRoute(down, 5, 6), [const GridPos(0, 5)]);
    });
  });

  group('PathValidator.check', () {
    test('clear route', () {
      final s = snake(0, [
        [2, 2],
        [2, 3],
      ], Direction.up);
      final r = PathValidator.check(s, _board(5, 5, [s]));
      expect(r.isClear, isTrue);
      expect(r.freeCells, 2);
    });

    test('blocked by another snake reports the blocker and free distance', () {
      final s = snake(0, [
        [2, 3],
        [2, 4],
      ], Direction.up);
      final blocker = snake(1, [
        [1, 1],
        [2, 1],
        [3, 1],
      ], Direction.left);
      final r = PathValidator.check(s, _board(5, 5, [s, blocker]));
      expect(r.isClear, isFalse);
      expect(r.blockingSnakeId, 1);
      expect(r.blockedAt, const GridPos(2, 1));
      expect(r.freeCells, 1);
      expect(r.blockedByWall, isFalse);
    });

    test('blocked by a wall', () {
      final s = snake(0, [
        [0, 2],
        [1, 2],
      ], Direction.left);
      final t = snake(1, [
        [4, 2],
        [3, 2],
      ], Direction.right);
      final up = snake(2, [
        [2, 3],
        [2, 4],
      ], Direction.up);
      final r = PathValidator.check(
        up,
        _board(5, 5, [s, t, up], {const GridPos(2, 0)}),
      );
      expect(r.isClear, isFalse);
      expect(r.blockedByWall, isTrue);
      expect(r.blockingSnakeId, isNull);
      expect(r.freeCells, 2);
    });

    test('a snake facing its own coil is blocked by itself', () {
      final selfBlock = snake(2, [
        [1, 1],
        [2, 1],
        [2, 2],
        [1, 2],
        [1, 3],
      ], Direction.down);
      final r2 = PathValidator.check(selfBlock, _board(4, 5, [selfBlock]));
      expect(r2.blockingSnakeId, 2);
    });

    test('works on 2x2 and wide boards', () {
      final tiny = snake(0, [
        [0, 0],
        [1, 0],
      ], Direction.left);
      expect(PathValidator.check(tiny, _board(2, 2, [tiny])).isClear, isTrue);
      final wide = snake(0, [
        [3, 0],
        [2, 0],
      ], Direction.right);
      final r = PathValidator.check(wide, _board(30, 1 + 1, [wide]));
      expect(r.route.length, 26);
      expect(r.isClear, isTrue);
    });
  });
}
