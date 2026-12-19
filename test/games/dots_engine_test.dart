import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/board/dots_boxes/logic/dots_engine.dart';

void main() {
  test('line counts and box sides', () {
    final g = DotsBoxes(3, 2);
    expect(g.lines, hasLength(3 * 3 + 2 * 4));
    expect(g.sides(0), [0, 3, 9, 10]);
    expect(g.boxesOf(3), [0, 3]); // middle horizontal touches two boxes
    expect(g.boxesOf(9), [0]); // left edge
  });

  test('closing a box scores it and keeps the turn', () {
    final g = DotsBoxes(2, 2);
    final s = g.sides(0);
    g.play(s[0]); // P0
    g.play(s[1]); // P1
    g.play(s[2]); // P0
    expect(g.turn, 1);
    expect(g.play(s[3]), [0]); // P1 closes box 0
    expect(g.boxes[0], 1);
    expect(g.turn, 1);
    expect(g.play(s[3]), isNull);
  });

  test('random games end with every box owned', () {
    final rng = Random(1);
    for (var k = 0; k < 20; k++) {
      final g = DotsBoxes(4, 4);
      while (!g.isOver) {
        final f = g.free;
        g.play(f[rng.nextInt(f.length)]);
      }
      expect(g.score(0) + g.score(1), 16);
    }
  });

  test('computer takes boxes, avoids third sides, beats random play', () {
    final g = DotsBoxes(2, 2);
    final s = g.sides(0);
    g
      ..play(s[0])
      ..play(s[1])
      ..play(s[2]);
    expect(g.chooseLine(), s[3]);
    final rng = Random(4);
    var wins = 0;
    for (var k = 0; k < 10; k++) {
      final t = DotsBoxes(4, 4);
      final ai = k % 2;
      while (!t.isOver) {
        t.play(
          t.turn == ai
              ? t.chooseLine(rng: rng)
              : t.free[rng.nextInt(t.free.length)],
        );
      }
      if (t.winner == ai) wins++;
    }
    expect(wins, greaterThanOrEqualTo(9));
  });

  test('JSON round trip rejects mismatched boxes', () {
    final g = DotsBoxes(3, 3)..play(0);
    expect(DotsBoxes.fromJson(g.toJson())!.lines, g.lines);
    final bad = g.toJson();
    (bad['b']! as List)[4] = 0;
    expect(DotsBoxes.fromJson(bad), isNull);
  });
}
