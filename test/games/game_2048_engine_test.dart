import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/puzzle/game_2048/logic/game_2048_engine.dart';

/// Engine with exactly the given rows (0 = empty), ids in reading order.
Game2048Engine board(List<List<int>> rows, {int seed = 1}) {
  final e = Game2048Engine(size: rows.length, seed: seed);
  final j = e.toJson();
  var id = 0;
  j['cells'] = [
    for (var r = 0; r < rows.length; r++)
      for (var c = 0; c < rows.length; c++)
        if (rows[r][c] != 0) [id++, rows[r][c], r, c],
  ];
  j['next'] = id;
  j['score'] = 0;
  return Game2048Engine.fromJson(j, seed: seed)!;
}

List<List<int>> grid(Game2048Engine e) => [
  for (var r = 0; r < e.size; r++)
    [for (var c = 0; c < e.size; c++) e.at(r, c)?.value ?? 0],
];

void main() {
  test('starts with two tiles of 2 or 4', () {
    final e = Game2048Engine(seed: 3);
    expect(e.tiles, hasLength(2));
    expect(e.tiles.every((t) => t.value == 2 || t.value == 4), isTrue);
  });

  test('a line merges each pair once: 2 2 2 2 → 4 4', () {
    final e = board([
      [2, 2, 2, 2],
      [0, 0, 0, 0],
      [0, 0, 0, 0],
      [0, 0, 0, 0],
    ]);
    expect(e.slide(SlideDir.left), isTrue);
    expect(grid(e)[0].take(2), [4, 4]);
    expect(e.score, 8);
    expect(e.lastMerged, hasLength(2));
    expect(e.tiles, hasLength(3)); // two merged tiles + one spawn
  });

  test('4 4 8 → 8 8 not 16 (a merged tile does not merge again)', () {
    final e = board([
      [0, 0, 0, 0],
      [4, 4, 8, 0],
      [0, 0, 0, 0],
      [0, 0, 0, 0],
    ]);
    e.slide(SlideDir.left);
    expect(grid(e)[1].take(2), [8, 8]);
  });

  test('sliding right and down pack towards that edge', () {
    final e = board([
      [2, 0, 2, 4],
      [0, 0, 0, 0],
      [0, 0, 0, 0],
      [0, 0, 0, 0],
    ]);
    e.slide(SlideDir.right);
    expect(grid(e)[0].skip(2), [4, 4]);
    final d = board([
      [2, 0, 0, 0],
      [2, 0, 0, 0],
      [0, 0, 0, 0],
      [8, 0, 0, 0],
    ]);
    d.slide(SlideDir.down);
    expect([for (final row in grid(d)) row[0]].skip(2), [4, 8]);
  });

  test('a move that changes nothing is refused and spawns nothing', () {
    final e = board([
      [2, 4, 0, 0],
      [0, 0, 0, 0],
      [0, 0, 0, 0],
      [0, 0, 0, 0],
    ]);
    expect(e.slide(SlideDir.left), isFalse);
    expect(e.tiles, hasLength(2));
    expect(e.moves, 0);
  });

  test('reaching the target is flagged; a jammed board has no moves', () {
    final e = board([
      [1024, 1024, 0],
      [0, 0, 0],
      [0, 0, 0],
    ]);
    e.slide(SlideDir.left);
    expect(e.reachedTarget, isTrue);
    final stuck = board([
      [2, 4, 2],
      [4, 2, 4],
      [2, 4, 2],
    ]);
    expect(stuck.hasMoves, isFalse);
  });

  test('undo restores tiles and score, once', () {
    final e = board([
      [2, 2, 0, 0],
      [0, 0, 0, 0],
      [0, 0, 0, 0],
      [0, 0, 0, 0],
    ]);
    e.slide(SlideDir.left);
    expect(e.undo(), isTrue);
    expect(grid(e)[0], [2, 2, 0, 0]);
    expect(e.tiles, hasLength(2));
    expect(e.score, 0);
    expect(e.undo(), isFalse);
  });

  test('random play keeps the board consistent and survives JSON', () {
    for (var seed = 0; seed < 20; seed++) {
      final e = Game2048Engine(seed: seed);
      var i = 0;
      while (e.hasMoves && i++ < 2000) {
        for (final d in SlideDir.values) {
          if (e.slide(SlideDir.values[(i + d.index) % 4])) break;
        }
        final cells = {for (final t in e.tiles) (t.row, t.col)};
        expect(cells.length, e.tiles.length);
      }
      final back = Game2048Engine.fromJson(e.toJson())!;
      expect(grid(back), grid(e));
      expect(back.score, e.score);
    }
  });
}
