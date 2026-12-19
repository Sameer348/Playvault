/// 2048 rules. Pure Dart, unit-testable.
///
/// Tiles keep a stable [Tile.id] while they slide so the view can animate
/// them. When two tiles merge, the one that moved into the other is listed
/// in [Game2048Engine.lastMerged] (with its final position) for one move.
library;

import 'dart:math';

enum SlideDir { up, down, left, right }

class Tile {
  Tile(this.id, this.value, this.row, this.col);
  final int id;
  int value;
  int row;
  int col;

  /// Created by the latest move (spawned).
  bool isNew = false;

  /// Grew by merging in the latest move.
  bool merged = false;
}

class Game2048Engine {
  Game2048Engine({this.size = 4, int? seed, this.target = 2048})
    : _rng = Random(seed) {
    _spawn();
    _spawn();
  }

  Game2048Engine._restore(this.size, this.target, int? seed)
    : _rng = Random(seed);

  final int size;
  final int target;
  final Random _rng;
  final List<Tile> tiles = [];

  /// Tiles that merged away in the latest move (drawn sliding, then gone).
  final List<Tile> lastMerged = [];
  int score = 0;
  int moves = 0;
  int _nextId = 0;
  bool reachedTarget = false;
  Map<String, Object?>? _undo;

  bool get canUndo => _undo != null;

  Tile? at(int r, int c) {
    for (final t in tiles) {
      if (t.row == r && t.col == c) return t;
    }
    return null;
  }

  int get maxTile => tiles.fold(0, (m, t) => max(m, t.value));

  void _spawn() {
    final free = <(int, int)>[
      for (var r = 0; r < size; r++)
        for (var c = 0; c < size; c++)
          if (at(r, c) == null) (r, c),
    ];
    if (free.isEmpty) return;
    final (r, c) = free[_rng.nextInt(free.length)];
    tiles.add(
      Tile(_nextId++, _rng.nextDouble() < 0.9 ? 2 : 4, r, c)..isNew = true,
    );
  }

  /// Slides every tile in [dir]. Returns false (nothing changes) when no
  /// tile can move. A successful move spawns one new tile.
  bool slide(SlideDir dir) {
    final before = _snapshot();
    for (final t in tiles) {
      t
        ..isNew = false
        ..merged = false;
    }
    lastMerged.clear();
    var moved = false;
    var gained = 0;
    for (var line = 0; line < size; line++) {
      // Cells of this line, in the order tiles travel towards.
      final cells = <(int, int)>[
        for (var k = 0; k < size; k++)
          switch (dir) {
            SlideDir.left => (line, k),
            SlideDir.right => (line, size - 1 - k),
            SlideDir.up => (k, line),
            SlideDir.down => (size - 1 - k, line),
          },
      ];
      final lineTiles = [for (final (r, c) in cells) ?at(r, c)];
      var slot = 0;
      Tile? last; // tile in the previous slot that may still merge
      for (final t in lineTiles) {
        if (last != null && !last.merged && last.value == t.value) {
          last
            ..value *= 2
            ..merged = true;
          gained += last.value;
          t
            ..row = last.row
            ..col = last.col;
          tiles.remove(t);
          lastMerged.add(t);
          moved = true;
          continue;
        }
        final (r, c) = cells[slot++];
        if (t.row != r || t.col != c) moved = true;
        t
          ..row = r
          ..col = c;
        last = t;
      }
    }
    if (!moved) {
      _restore(before);
      lastMerged.clear();
      return false;
    }
    _undo = before;
    score += gained;
    moves++;
    _spawn();
    if (!reachedTarget && maxTile >= target) reachedTarget = true;
    return true;
  }

  bool get hasMoves {
    if (tiles.length < size * size) return true;
    for (final t in tiles) {
      final right = at(t.row, t.col + 1);
      final down = at(t.row + 1, t.col);
      if (right?.value == t.value || down?.value == t.value) return true;
    }
    return false;
  }

  /// Steps back one move (only one level of undo).
  bool undo() {
    final u = _undo;
    if (u == null) return false;
    _restore(u);
    _undo = null;
    lastMerged.clear();
    return true;
  }

  Map<String, Object?> _snapshot() => {
    'cells': [
      for (final t in tiles) [t.id, t.value, t.row, t.col],
    ],
    'score': score,
    'moves': moves,
    'reached': reachedTarget,
  };

  void _restore(Map<String, Object?> s) {
    tiles
      ..clear()
      ..addAll([
        for (final c in s['cells']! as List)
          Tile((c as List)[0] as int, c[1] as int, c[2] as int, c[3] as int),
      ]);
    score = s['score']! as int;
    moves = s['moves']! as int;
    reachedTarget = s['reached']! as bool;
  }

  Map<String, Object?> toJson() => {
    'v': 1,
    'size': size,
    'target': target,
    'next': _nextId,
    ..._snapshot(),
  };

  static Game2048Engine? fromJson(Map<String, Object?> j, {int? seed}) {
    try {
      if (j['v'] != 1) return null;
      final e = Game2048Engine._restore(
        j['size']! as int,
        j['target']! as int,
        seed,
      );
      e._restore(j);
      e._nextId = j['next']! as int;
      final cells = {for (final t in e.tiles) (t.row, t.col)};
      final valid =
          cells.length == e.tiles.length &&
          e.tiles.every(
            (t) =>
                t.row >= 0 &&
                t.col >= 0 &&
                t.row < e.size &&
                t.col < e.size &&
                t.value >= 2 &&
                t.id < e._nextId,
          );
      return valid ? e : null;
    } catch (_) {
      return null;
    }
  }
}
