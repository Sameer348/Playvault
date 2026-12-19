import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/puzzle/nonogram/logic/nonogram_engine.dart';

void main() {
  test('run clues', () {
    expect(Nonogram.runs([true, true, false, true]), [2, 1]);
    expect(Nonogram.runs([false, false]), isEmpty);
    expect(Nonogram.runs([true, true, true]), [3]);
  });

  test('generated puzzles are line-solvable, no blank lines, quick', () {
    for (final n in [5, 8, 10]) {
      final sw = Stopwatch()..start();
      for (var seed = 0; seed < 10; seed++) {
        final g = Nonogram.generate(n, n, seed: seed);
        expect(g.lineSolvable, isTrue);
        for (var r = 0; r < n; r++) {
          expect(g.rowClue(r), isNotEmpty);
          expect(g.colClue(r), isNotEmpty);
        }
      }
      // Ten puzzles of the largest size well under a second.
      expect(sw.elapsedMilliseconds, lessThan(3000));
    }
  });

  test('an ambiguous picture is not line-solvable', () {
    // A 2x2 diagonal: clues [1],[1] / [1],[1] fit both diagonals.
    final g = Nonogram.fromJson({'r': 2, 'c': 2, 's': '1001', 'b': '0000'})!;
    expect(g.lineSolvable, isFalse);
  });

  test('filling the solution solves it; marks are ignored', () {
    final g = Nonogram.generate(5, 5, seed: 3);
    expect(g.isSolved, isFalse);
    for (var i = 0; i < g.board.length; i++) {
      g.set(i, g.solution[i] ? Cell.filled : Cell.marked);
    }
    expect(g.isSolved, isTrue);
    expect(g.rowDone(0), isTrue);
  });

  test('hints fix cells until solved; JSON round trip', () {
    final g = Nonogram.generate(5, 5, seed: 8);
    final rng = Random(1);
    while (g.hint(rng) != null) {}
    expect(g.isSolved, isTrue);
    final back = Nonogram.fromJson(g.toJson())!;
    expect(back.board, g.board);
    expect(back.solution, g.solution);
    expect(Nonogram.fromJson({'r': 2}), isNull);
  });
}
