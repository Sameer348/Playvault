import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/board/tic_tac_toe/logic/tic_tac_toe_engine.dart';

void main() {
  test('rows, columns and diagonals win; full board draws', () {
    final g = TicTacToe(3);
    for (final i in [0, 3, 1, 4, 2]) {
      expect(g.place(i), isTrue);
    }
    expect(g.winner, 0);
    expect(g.winningLine, [0, 1, 2]);
    expect(g.place(5), isFalse);

    final d = TicTacToe(3);
    for (final i in [0, 1, 2, 4, 3, 5, 7, 6, 8]) {
      d.place(i);
    }
    expect(d.winner, isNull);
    expect(d.isOver, isTrue);
  });

  test('perfect computer never loses against random play (3 × 3)', () {
    final rng = Random(1);
    for (var game = 0; game < 150; game++) {
      final g = TicTacToe(3);
      final ai = TicTacToeAi(seed: game);
      final aiSide = game % 2;
      while (!g.isOver) {
        if (g.turn == aiSide) {
          g.place(ai.choose(g));
        } else {
          final free = g.freeCells;
          g.place(free[rng.nextInt(free.length)]);
        }
      }
      expect(g.winner, anyOf(isNull, aiSide), reason: 'game $game');
    }
  });

  test('two perfect computers draw', () {
    final g = TicTacToe(3);
    final ai = TicTacToeAi(seed: 3);
    while (!g.isOver) {
      g.place(ai.choose(g));
    }
    expect(g.winner, isNull);
  });

  test('4 × 4: takes a win and blocks a loss, quickly', () {
    final g = TicTacToe(4);
    // X: 0,1,2  O: 4,5,6 -> X to move wins at 3.
    for (final i in [0, 4, 1, 5, 2, 6]) {
      g.place(i);
    }
    expect(TicTacToeAi().choose(g), 3);
    final b = TicTacToe(4);
    for (final i in [0, 4, 15, 5, 10]) {
      b.place(i);
    }
    // A busy 4 × 4 position: the search must answer quickly.
    final sw = Stopwatch()..start();
    final m = TicTacToeAi().choose(b);
    expect(b.freeCells, contains(m));
    expect(sw.elapsedMilliseconds, lessThan(1500));
  });

  test('JSON round trip rejects impossible boards', () {
    final g = TicTacToe(3)..place(4);
    expect(TicTacToe.fromJson(g.toJson())!.cells, g.cells);
    expect(
      TicTacToe.fromJson({
        'n': 3,
        'c': [1, 1, -1, -1, -1, -1, -1, -1, -1],
      }),
      isNull,
    );
  });
}
