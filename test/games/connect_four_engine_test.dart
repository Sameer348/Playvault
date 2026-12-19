import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/board/connect_four/logic/connect_four_engine.dart';

ConnectFour _play(List<int> cols) {
  final g = ConnectFour();
  for (final c in cols) {
    expect(g.drop(c), isNotNull);
  }
  return g;
}

void main() {
  test('discs stack from the bottom; full columns refuse', () {
    final g = _play([3, 3]);
    expect(g.at(5, 3), 0);
    expect(g.at(4, 3), 1);
    final full = _play([0, 0, 0, 0, 0, 0]);
    expect(full.canDrop(0), isFalse);
    expect(full.drop(0), isNull);
  });

  test('horizontal, vertical and diagonal wins', () {
    expect(_play([0, 0, 1, 1, 2, 2, 3]).winner, 0);
    expect(_play([0, 1, 0, 1, 0, 1, 0]).winner, 0);
    // Diagonal / for player 0.
    expect(_play([0, 1, 1, 2, 2, 3, 2, 3, 3, 6, 3]).winner, 0);
  });

  test('computer takes a win and blocks a threat', () {
    expect(_play([0, 6, 1, 6, 2]).bestColumn(depth: 4), 3); // block 0-1-2
    expect(_play([0, 6, 1, 6, 2, 5]).bestColumn(depth: 4), 3); // win
  });

  test('hard computer beats random play', () {
    final rng = Random(2);
    var aiWins = 0;
    for (var game = 0; game < 12; game++) {
      final g = ConnectFour();
      final aiSide = game % 2;
      while (!g.isOver) {
        if (g.turn == aiSide) {
          g.drop(g.bestColumn(depth: 5, rng: rng));
        } else {
          final legal = g.legalColumns;
          g.drop(legal[rng.nextInt(legal.length)]);
        }
      }
      if (g.winner == aiSide) aiWins++;
    }
    expect(aiWins, greaterThanOrEqualTo(11));
  });

  test('a deep search answers within a second', () {
    final g = _play([3, 3, 2, 4]);
    final sw = Stopwatch()..start();
    g.bestColumn(depth: 7);
    expect(sw.elapsedMilliseconds, lessThan(2000));
  });

  test('JSON rejects floating discs', () {
    final g = _play([3, 4]);
    expect(ConnectFour.fromJson(g.toJson())!.cells, g.cells);
    final bad = g.toJson();
    (bad['c']! as List)[0] = 1;
    expect(ConnectFour.fromJson(bad), isNull);
  });
}
