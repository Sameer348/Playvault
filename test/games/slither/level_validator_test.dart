import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/arrow/slither_out/logic/level_generator.dart';
import 'package:offline_games_platform/games/arrow/slither_out/logic/level_validator.dart';
import 'package:offline_games_platform/games/arrow/slither_out/logic/snake_model.dart';

import 'helpers.dart';

void main() {
  group('LevelValidator', () {
    test('finds an escape order for a chained level', () {
      final l = level(5, 5, [
        snake(0, [
          [2, 3],
          [2, 4],
        ], Direction.up), // waits for 1
        snake(1, [
          [2, 1],
          [3, 1],
        ], Direction.left), // waits for 2
        snake(2, [
          [1, 1],
          [1, 2],
        ], Direction.up), // free
      ]);
      final r = LevelValidator.validate(l);
      expect(r.isSolvable, isTrue);
      expect(r.solution, [2, 1, 0]);
      expect(r.depth, 3);
    });

    test('detects a deadlock (two snakes facing each other)', () {
      final l = level(6, 3, [
        snake(0, [
          [2, 1],
          [1, 1],
        ], Direction.right),
        snake(1, [
          [3, 1],
          [4, 1],
        ], Direction.left),
      ]);
      final r = LevelValidator.validate(l);
      expect(r.isSolvable, isFalse);
      expect(r.stuckSnakes, [0, 1]);
    });

    test('detects a cycle of four snakes', () {
      final l = level(4, 4, [
        snake(0, [
          [1, 1],
          [0, 1],
        ], Direction.right), // into (2,1)
        snake(1, [
          [2, 1],
          [2, 0],
        ], Direction.down), // into (2,2)
        snake(2, [
          [2, 2],
          [3, 2],
        ], Direction.left), // into (1,2)
        snake(3, [
          [1, 2],
          [1, 3],
        ], Direction.up), // into (1,1)
      ]);
      expect(LevelValidator.isSolvable(l), isFalse);
    });

    test('a wall in the only route makes a level unsolvable', () {
      final l = level(
        4,
        4,
        [
          snake(0, [
            [1, 2],
            [1, 3],
          ], Direction.up),
        ],
        walls: {const GridPos(1, 0)},
      );
      expect(LevelValidator.validate(l).stuckSnakes, [0]);
    });

    test('reports structural errors', () {
      expect(
        LevelValidator.structuralErrors(level(4, 4, [])),
        contains('Level has no snakes'),
      );
      final overlap = level(4, 4, [
        snake(0, [
          [1, 1],
          [1, 2],
        ], Direction.up),
        snake(1, [
          [1, 2],
          [2, 2],
        ], Direction.left),
      ]);
      expect(
        LevelValidator.structuralErrors(overlap).single,
        contains('overlaps'),
      );
      final broken = level(4, 4, [
        snake(0, [
          [0, 0],
          [2, 0],
        ], Direction.left),
      ]);
      expect(
        LevelValidator.structuralErrors(broken).single,
        contains('broken'),
      );
      final outside = level(4, 4, [
        snake(0, [
          [3, 0],
          [4, 0],
        ], Direction.left),
      ]);
      expect(
        LevelValidator.structuralErrors(outside).single,
        contains('outside'),
      );
      final neck = level(4, 4, [
        snake(0, [
          [1, 1],
          [1, 2],
        ], Direction.down),
      ]);
      expect(LevelValidator.structuralErrors(neck).single, contains('neck'));
      final short = level(4, 4, [
        snake(0, [
          [1, 1],
        ], Direction.down),
      ]);
      expect(
        LevelValidator.structuralErrors(short).single,
        contains('shorter'),
      );
      final onWall = level(
        4,
        4,
        [
          snake(0, [
            [1, 1],
            [1, 2],
          ], Direction.up),
        ],
        walls: {const GridPos(1, 2)},
      );
      expect(
        LevelValidator.structuralErrors(onWall).single,
        contains('overlaps'),
      );
    });
  });

  group('LevelGenerator', () {
    test('is deterministic for a level number', () {
      final a = LevelGenerator(42).generate().toJson();
      final b = LevelGenerator(42).generate().toJson();
      expect(a, b);
    });

    test('generates solvable boards across sizes and seeds', () {
      for (final p in const [
        GeneratorParams(
          width: 3,
          height: 3,
          fill: 0.9,
          minLen: 2,
          maxLen: 3,
          walls: 0,
          minDepth: 1,
        ),
        GeneratorParams(
          width: 4,
          height: 7,
          fill: 0.8,
          minLen: 2,
          maxLen: 4,
          walls: 1,
          minDepth: 2,
        ),
        GeneratorParams(
          width: 12,
          height: 16,
          fill: 0.92,
          minLen: 3,
          maxLen: 10,
          walls: 8,
          minDepth: 6,
        ),
      ]) {
        for (var seed = 0; seed < 5; seed++) {
          final l = LevelGenerator(
            1,
            params: p,
            seed: seed,
          ).generate(candidates: 8);
          expect(
            LevelValidator.validate(l).isSolvable,
            isTrue,
            reason: '${p.width}x${p.height} seed $seed',
          );
        }
      }
    });
  });
}
