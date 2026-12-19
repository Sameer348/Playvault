import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/games/sorting/water_sort/logic/water_sort_logic.dart';

WaterSortLogic _make(List<List<int>> tubes) =>
    WaterSortLogic(level: 1, difficulty: Difficulty.easy, tubes: tubes);

void main() {
  group('pour rules', () {
    test('pours whole top run into empty tube', () {
      final g = _make([
        [0, 1, 1],
        [],
      ]);
      final m = g.pour(0, 1)!;
      expect(m.amount, 2);
      expect(g.tubes, [
        [0],
        [1, 1],
      ]);
      expect(g.moves, 1);
    });

    test('pour limited by free space', () {
      final g = _make([
        [0, 1, 1, 1],
        [2, 2, 1],
      ]);
      expect(g.pour(0, 1)!.amount, 1);
      expect(g.tubes[0], [0, 1, 1]);
      expect(g.tubes[1], [2, 2, 1, 1]);
    });

    test(
      'cannot pour onto different colour, into full tube, or from empty',
      () {
        final g = _make([
          [0, 1],
          [0, 2],
          [3, 3, 3, 3],
          [],
        ]);
        expect(g.canPour(0, 1), isFalse); // 1 onto 2
        expect(g.canPour(0, 2), isFalse); // full
        expect(g.canPour(3, 0), isFalse); // empty source
        expect(g.canPour(0, 0), isFalse); // same tube
        expect(g.pour(0, 1), isNull);
        expect(g.moves, 0);
      },
    );

    test('undo restores exact previous state', () {
      final g = _make([
        [0, 1, 1],
        [1],
        [],
      ]);
      final before = g.tubes.map((t) => [...t]).toList();
      g.pour(0, 1);
      expect(g.undo(), isNotNull);
      expect(g.tubes, before);
      expect(g.undo(), isNull);
    });

    test('solved detection', () {
      expect(
        _make([
          [0, 0, 0, 0],
          [1, 1, 1, 1],
          [],
        ]).isSolved,
        isTrue,
      );
      expect(
        _make([
          [0, 0, 0, 1],
          [1, 1, 1, 0],
          [],
        ]).isSolved,
        isFalse,
      );
    });
  });

  group('generator and solver', () {
    test('levels are deterministic', () {
      final a = WaterSortLogic.generate(5, Difficulty.medium);
      final b = WaterSortLogic.generate(5, Difficulty.medium);
      expect(a.tubes, b.tubes);
    });

    test('every generated level is solvable by replaying the solution', () {
      for (final d in Difficulty.values) {
        for (var level = 1; level <= 25; level += 3) {
          final g = WaterSortLogic.generate(level, d);
          expect(g.isSolved, isFalse);
          // Each colour appears exactly capacity times.
          final counts = <int, int>{};
          for (final t in g.tubes) {
            for (final c in t) {
              counts[c] = (counts[c] ?? 0) + 1;
            }
          }
          expect(counts.values.every((n) => n == g.capacity), isTrue);

          final path = WaterSortLogic.solve(g.tubes, g.capacity)!;
          for (final m in path) {
            expect(g.pour(m.from, m.to), isNotNull, reason: '$d L$level $m');
          }
          expect(g.isSolved, isTrue, reason: '$d level $level');
        }
      }
    });

    test('hint leads to a solution when followed', () {
      final g = WaterSortLogic.generate(8, Difficulty.hard);
      var guard = 0;
      while (!g.isSolved && guard++ < 500) {
        final h = g.hint()!;
        g.pour(h.from, h.to);
      }
      expect(g.isSolved, isTrue);
    });

    test('dead position has no hint', () {
      final g = _make([
        [0, 1, 0, 1],
        [1, 0, 1, 0],
      ]);
      expect(g.hasLegalMove, isFalse);
      expect(g.hint(), isNull);
    });
  });

  test('save/load round trip keeps progress and undo history', () {
    final g = WaterSortLogic.generate(3, Difficulty.easy);
    final h = g.hint()!;
    g.pour(h.from, h.to);
    final restored = WaterSortLogic.fromJson(g.toJson())!;
    expect(restored.tubes, g.tubes);
    expect(restored.moves, g.moves);
    expect(restored.history.length, 1);
    expect(restored.undo(), isNotNull);
    expect(WaterSortLogic.fromJson({'v': 99}), isNull);
  });
}
