/// Sliding tiles (the 15-puzzle family) on an n × n board. Pure Dart.
library;

import 'dart:math';

class SlidingPuzzle {
  SlidingPuzzle._(this.n, this.tiles, this.moves);

  /// A solved board scrambled by random legal slides, so it is always
  /// solvable. [scramble] slides are made (never undoing the last one).
  factory SlidingPuzzle.shuffled(int n, {int? seed, int? scramble}) {
    final rng = Random(seed);
    final p = SlidingPuzzle._(n, [for (var i = 1; i < n * n; i++) i, 0], 0);
    var last = -1;
    final steps = scramble ?? n * n * 30;
    for (var k = 0; k < steps; k++) {
      final options = p._neighbours(p.blank).where((t) => t != last).toList();
      final pick = options[rng.nextInt(options.length)];
      last = p.blank;
      p._swap(pick);
    }
    // Never hand out an already solved board.
    if (p.isSolved) p._swap(p._neighbours(p.blank).first);
    p.moves = 0;
    return p;
  }

  final int n;

  /// Tile numbers by cell; 0 is the gap.
  final List<int> tiles;
  int moves;

  int get blank => tiles.indexOf(0);

  bool get isSolved {
    for (var i = 0; i < tiles.length - 1; i++) {
      if (tiles[i] != i + 1) return false;
    }
    return true;
  }

  /// Tile [i] is where it belongs.
  bool inPlace(int i) => tiles[i] != 0 && tiles[i] == i + 1;

  List<int> _neighbours(int cell) {
    final r = cell ~/ n, c = cell % n;
    return [
      if (r > 0) cell - n,
      if (r < n - 1) cell + n,
      if (c > 0) cell - 1,
      if (c < n - 1) cell + 1,
    ];
  }

  void _swap(int cell) {
    final b = blank;
    tiles[b] = tiles[cell];
    tiles[cell] = 0;
  }

  /// Slides the tile at [cell] towards the gap, together with every tile
  /// between them when they share a row or column. Returns the cells moved.
  List<int> tap(int cell) {
    final b = blank;
    if (cell == b) return const [];
    final br = b ~/ n, bc = b % n, r = cell ~/ n, c = cell % n;
    if (br != r && bc != c) return const [];
    final step = br == r ? (c > bc ? 1 : -1) : (r > br ? n : -n);
    final moved = <int>[];
    var at = b;
    while (at != cell) {
      final next = at + step;
      tiles[at] = tiles[next];
      tiles[next] = 0;
      moved.add(next);
      at = next;
    }
    moves += moved.length;
    return moved;
  }

  /// Slides the gap's neighbour in direction (dr, dc) into the gap (for
  /// swipes and arrow keys: the tile moves the way the finger moves).
  bool slide(int dr, int dc) {
    final b = blank;
    final r = b ~/ n - dr, c = b % n - dc;
    if (r < 0 || r >= n || c < 0 || c >= n) return false;
    return tap(r * n + c).isNotEmpty;
  }

  Map<String, Object?> toJson() => {'n': n, 't': List.of(tiles), 'm': moves};

  static SlidingPuzzle? fromJson(Map<String, Object?> j) {
    try {
      final n = j['n']! as int;
      final t = (j['t']! as List).cast<int>();
      if (t.length != n * n) return null;
      if ((List.of(t)..sort()).asMap().entries.any((e) => e.key != e.value)) {
        return null;
      }
      final p = SlidingPuzzle._(n, List.of(t), j['m']! as int);
      return p.solvable ? p : null;
    } catch (_) {
      return null;
    }
  }

  /// Standard parity test for n × n sliding puzzles.
  bool get solvable {
    final seq = tiles.where((t) => t != 0).toList();
    var inv = 0;
    for (var i = 0; i < seq.length; i++) {
      for (var k = i + 1; k < seq.length; k++) {
        if (seq[i] > seq[k]) inv++;
      }
    }
    if (n.isOdd) return inv.isEven;
    final blankRowFromBottom = n - blank ~/ n;
    return (inv + blankRowFromBottom).isOdd;
  }
}
