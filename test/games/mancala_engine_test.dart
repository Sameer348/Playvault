import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/board/mancala/logic/mancala_engine.dart';

void main() {
  test('sowing from pit 2 with 4 seeds ends in the store: go again', () {
    final g = Mancala();
    expect(g.play(2), [3, 4, 5, 6]);
    expect(g.store(0), 1);
    expect(g.turn, 0);
    expect(g.play(8), isNull); // not player 0's pit
  });

  test('sowing skips the opponent store', () {
    final g = Mancala(seeds: 0)
      ..pits[5] = 10
      ..pits[12] = 1;
    final path = g.play(5)!;
    expect(path, isNot(contains(13)));
    expect(path.last, 2);
  });

  test('ending in an own empty pit captures the opposite pit', () {
    final g = Mancala(seeds: 0)
      ..pits[0] = 1
      ..pits[11] = 5
      ..pits[9] = 1;
    g.play(0); // lands in pit 1 (empty); opposite is pit 11
    expect(g.pits[1], 0);
    expect(g.pits[11], 0);
    expect(g.store(0), 6);
    expect(g.turn, 1);
  });

  test('the game ends when a side is empty and seeds are swept', () {
    final g = Mancala(seeds: 0)
      ..pits[5] = 1
      ..pits[7] = 3;
    g.play(5);
    expect(g.isOver, isTrue);
    expect(g.store(1), 3);
    expect(g.winner, 1);
  });

  test('seed count is conserved; the computer beats random play', () {
    final rng = Random(3);
    var wins = 0;
    for (var k = 0; k < 10; k++) {
      final g = Mancala();
      final ai = k % 2;
      while (!g.isOver) {
        final m = g.turn == ai
            ? g.bestMove(depth: 5, rng: rng)
            : g.legalMoves()[rng.nextInt(g.legalMoves().length)];
        g.play(m);
        expect(g.pits.reduce((a, b) => a + b), 48);
      }
      if (g.winner == ai) wins++;
    }
    expect(wins, greaterThanOrEqualTo(9));
  });

  test('JSON round trip', () {
    final g = Mancala()..play(1);
    expect(Mancala.fromJson(g.toJson())!.pits, g.pits);
    expect(
      Mancala.fromJson({
        'p': [1],
        't': 0,
      }),
      isNull,
    );
  });
}
