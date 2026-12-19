import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/arrow/slither_out/logic/collision_detector.dart';
import 'package:offline_games_platform/games/arrow/slither_out/logic/snake_model.dart';

import 'helpers.dart';

void main() {
  group('CollisionDetector', () {
    final a = snake(0, [
      [1, 1],
      [1, 2],
    ], Direction.up);
    final b = snake(1, [
      [3, 3],
      [2, 3],
      [2, 4],
    ], Direction.right);

    CollisionDetector board() => CollisionDetector(
      width: 5,
      height: 6,
      walls: {const GridPos(4, 0)},
      snakes: [a, b],
    );

    test('reports snake owners, walls and empty cells', () {
      final d = board();
      expect(d.snakeAt(const GridPos(1, 2)), 0);
      expect(d.snakeAt(const GridPos(2, 4)), 1);
      expect(d.snakeAt(const GridPos(0, 0)), isNull);
      expect(d.contentAt(const GridPos(4, 0)), CellContent.wall);
      expect(d.contentAt(const GridPos(3, 3)), CellContent.snake);
      expect(d.contentAt(const GridPos(0, 5)), CellContent.empty);
    });

    test('out of bounds cells are neither walls nor snakes', () {
      final d = board();
      expect(d.inBounds(const GridPos(-1, 0)), isFalse);
      expect(d.inBounds(const GridPos(5, 0)), isFalse);
      expect(d.snakeAt(const GridPos(9, 9)), isNull);
      expect(d.isWall(const GridPos(-1, -1)), isFalse);
    });

    test('remove and add update occupancy', () {
      final d = board();
      d.remove(a);
      expect(d.isFree(const GridPos(1, 1)), isTrue);
      d.add(a);
      expect(d.snakeAt(const GridPos(1, 1)), 0);
    });

    test('removing one snake never clears another snake\'s cells', () {
      final d = board();
      d.remove(b);
      expect(d.snakeAt(const GridPos(1, 2)), 0);
    });
  });
}
