import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/board/checkers/logic/checkers_engine.dart';

int sq(int r, int c) => r * 8 + c;

Checkers _empty({int turn = 0}) {
  final g = Checkers();
  for (var i = 0; i < 64; i++) {
    g.cells[i] = -1;
  }
  g.turn = turn;
  return g;
}

void main() {
  test('start: 12 pieces each, dark has 7 opening moves', () {
    final g = Checkers();
    expect(g.count(0), 12);
    expect(g.count(1), 12);
    expect(g.legalMoves(), hasLength(7));
  });

  test('captures are compulsory and multi-jumps continue', () {
    final g = _empty()
      ..cells[sq(5, 2)] = 0
      ..cells[sq(4, 3)] = 1
      ..cells[sq(2, 5)] = 1
      ..cells[sq(6, 7)] = 0;
    final moves = g.legalMoves();
    expect(moves, hasLength(1));
    expect(moves.single.path, [sq(5, 2), sq(3, 4), sq(1, 6)]);
    g.apply(moves.single);
    expect(g.count(1), 0);
    expect(g.isOver, isTrue);
    expect(g.winner, 0);
  });

  test('reaching the far row crowns and ends the move', () {
    final g = _empty()
      ..cells[sq(2, 1)] = 0
      ..cells[sq(1, 2)] = 1
      ..cells[sq(1, 4)] = 1
      ..cells[sq(7, 0)] = 1;
    final m = g.legalMoves().single;
    expect(m.path, [sq(2, 1), sq(0, 3)]);
    g.apply(m);
    expect(g.cells[sq(0, 3)], 2);
    expect(g.turn, 1);
  });

  test('kings move backwards; men do not', () {
    final g = _empty()
      ..cells[sq(4, 3)] = 2
      ..cells[sq(4, 5)] = 0
      ..cells[sq(0, 1)] = 1;
    final fromKing = g.movesFrom(sq(4, 3)).map((m) => m.to).toSet();
    expect(fromKing, {sq(3, 2), sq(3, 4), sq(5, 2), sq(5, 4)});
    final fromMan = g.movesFrom(sq(4, 5)).map((m) => m.to).toSet();
    expect(fromMan, {sq(3, 4), sq(3, 6)});
  });

  test('random games end, and the computer beats random play', () {
    final rng = Random(3);
    var wins = 0;
    for (var game = 0; game < 6; game++) {
      final g = Checkers();
      final aiSide = game % 2;
      var guard = 0;
      while (!g.isOver && guard++ < 400) {
        if (g.turn == aiSide) {
          g.apply(g.bestMove(depth: 4, rng: rng));
        } else {
          final m = g.legalMoves();
          g.apply(m[rng.nextInt(m.length)]);
        }
      }
      expect(g.isOver, isTrue);
      if (g.winner == aiSide) wins++;
    }
    expect(wins, greaterThanOrEqualTo(5));
  });

  test('JSON round trip refuses pieces on light squares', () {
    final g = Checkers()..apply(Checkers().legalMoves().first);
    final back = Checkers.fromJson(g.toJson())!;
    expect(back.cells, g.cells);
    expect(back.turn, 1);
    final bad = g.toJson();
    (bad['c']! as List)[0] = 0;
    expect(Checkers.fromJson(bad), isNull);
  });
}
