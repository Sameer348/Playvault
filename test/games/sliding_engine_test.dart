import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/puzzle/sliding_tiles/logic/sliding_engine.dart';

void main() {
  test('shuffled boards are solvable and not already solved', () {
    for (final n in [3, 4, 5]) {
      for (var seed = 0; seed < 30; seed++) {
        final p = SlidingPuzzle.shuffled(n, seed: seed);
        expect(p.solvable, isTrue);
        expect(p.isSolved, isFalse);
        expect(p.moves, 0);
      }
    }
  });

  test('tapping a tile in line with the gap slides the whole run', () {
    // 1 2 3 / 4 5 6 / 7 8 _  -> tap 7 slides 7 and 8 right.
    final p = SlidingPuzzle.fromJson({
      'n': 3,
      't': [1, 2, 3, 4, 5, 6, 7, 8, 0],
      'm': 0,
    })!;
    expect(p.isSolved, isTrue);
    expect(p.tap(6), [7, 6]);
    expect(p.tiles.sublist(6), [0, 7, 8]);
    expect(p.moves, 2);
    expect(p.tap(4), isEmpty); // not in line with the gap
    expect(p.slide(0, -1), isTrue); // swipe left: 7 moves into the gap
    expect(p.tiles.sublist(6), [7, 0, 8]);
  });

  test('even a short scramble leaves the board unsolved', () {
    final p = SlidingPuzzle.shuffled(4, seed: 9, scramble: 12);
    expect(p.isSolved, isFalse);
  });

  test('JSON rejects unsolvable and malformed boards', () {
    final p = SlidingPuzzle.shuffled(4, seed: 2);
    expect(SlidingPuzzle.fromJson(p.toJson())!.tiles, p.tiles);
    // Swapping two tiles makes any board unsolvable.
    final bad = List.of(p.tiles);
    final a = bad.indexOf(1), b = bad.indexOf(2);
    bad[a] = 2;
    bad[b] = 1;
    expect(SlidingPuzzle.fromJson({'n': 4, 't': bad, 'm': 0}), isNull);
    expect(
      SlidingPuzzle.fromJson({
        'n': 3,
        't': [1, 1],
        'm': 0,
      }),
      isNull,
    );
  });
}
