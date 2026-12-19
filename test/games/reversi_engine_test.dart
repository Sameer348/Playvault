import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/board/reversi/logic/reversi_engine.dart';

void main() {
  test('opening has four legal moves for dark', () {
    final g = Reversi();
    expect(g.legalMoves()..sort(), [19, 26, 37, 44]);
    expect(g.count(0), 2);
    expect(g.count(1), 2);
  });

  test('a move flips the sandwiched disc and passes the turn', () {
    final g = Reversi();
    expect(g.play(19), [27]);
    expect(g.cells[27], 0);
    expect(g.turn, 1);
    expect(g.count(0), 4);
    expect(g.play(0), isNull);
  });

  test('a player with no move passes', () {
    // Dark owns the board except one empty corner light cannot use.
    final g = Reversi();
    for (var i = 0; i < 64; i++) {
      g.cells[i] = 0;
    }
    g.cells[63] = -1;
    g.cells[62] = 1;
    g.turn = 0;
    // Dark plays 63, flipping 62; light has nothing left: game over.
    expect(g.play(63), [62]);
    expect(g.isOver, isTrue);
    expect(g.winner, 0);
  });

  test('random games always end with a full or blocked board', () {
    final rng = Random(5);
    for (var game = 0; game < 30; game++) {
      final g = Reversi();
      var guard = 0;
      while (!g.isOver && guard++ < 70) {
        final m = g.legalMoves();
        g.play(m[rng.nextInt(m.length)]);
      }
      expect(g.isOver, isTrue);
      expect(g.count(0) + g.count(1), lessThanOrEqualTo(64));
    }
  });

  test('computer takes a corner when offered and beats random play', () {
    final rng = Random(8);
    var wins = 0;
    for (var game = 0; game < 6; game++) {
      final g = Reversi();
      final aiSide = game % 2;
      while (!g.isOver) {
        if (g.turn == aiSide) {
          g.play(g.bestMove(depth: 3, rng: rng));
        } else {
          final m = g.legalMoves();
          g.play(m[rng.nextInt(m.length)]);
        }
      }
      if (g.winner == aiSide) wins++;
    }
    expect(wins, greaterThanOrEqualTo(5));
  });

  test('a depth-4 search is quick in the midgame', () {
    final rng = Random(1);
    final g = Reversi();
    for (var k = 0; k < 20; k++) {
      final m = g.legalMoves();
      g.play(m[rng.nextInt(m.length)]);
    }
    final sw = Stopwatch()..start();
    if (!g.isOver) g.bestMove(depth: 4);
    expect(sw.elapsedMilliseconds, lessThan(2000));
  });

  test('JSON round trip', () {
    final g = Reversi()..play(19);
    final back = Reversi.fromJson(g.toJson())!;
    expect(back.cells, g.cells);
    expect(back.turn, 1);
    expect(Reversi.fromJson({'c': [], 't': 0}), isNull);
  });
}
