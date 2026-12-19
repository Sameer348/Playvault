/// Connect Four on a 7 × 6 board. Pure Dart.
library;

import 'dart:math';

class ConnectFour {
  ConnectFour() : cells = List.filled(rows * cols, -1);
  ConnectFour._(this.cells, this.lastMove);

  static const rows = 6;
  static const cols = 7;

  /// Row 0 is the top. -1 empty, 0 = first player, 1 = second.
  final List<int> cells;
  int? lastMove;

  ConnectFour copy() => ConnectFour._(List.of(cells), lastMove);

  int at(int r, int c) => cells[r * cols + c];
  int get filled => cells.where((v) => v >= 0).length;
  int get turn => filled.isEven ? 0 : 1;

  bool canDrop(int c) => c >= 0 && c < cols && at(0, c) < 0;
  List<int> get legalColumns => [
    for (var c = 0; c < cols; c++)
      if (canDrop(c)) c,
  ];

  /// Row the next disc in column [c] lands on, or -1 when full.
  int landingRow(int c) {
    for (var r = rows - 1; r >= 0; r--) {
      if (at(r, c) < 0) return r;
    }
    return -1;
  }

  /// Drops a disc for the side to move. Returns its cell index, or null.
  int? drop(int c) {
    if (isOver || !canDrop(c)) return null;
    final i = landingRow(c) * cols + c;
    cells[i] = turn;
    lastMove = i;
    return i;
  }

  void _undoDrop(int i) {
    cells[i] = -1;
  }

  static final List<List<int>> windows = () {
    final w = <List<int>>[];
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        for (final (dr, dc) in const [(0, 1), (1, 0), (1, 1), (1, -1)]) {
          final er = r + dr * 3, ec = c + dc * 3;
          if (er < 0 || er >= rows || ec < 0 || ec >= cols) continue;
          w.add([for (var k = 0; k < 4; k++) (r + dr * k) * cols + c + dc * k]);
        }
      }
    }
    return w;
  }();

  List<int>? get winningLine {
    for (final w in windows) {
      final v = cells[w[0]];
      if (v >= 0 && cells[w[1]] == v && cells[w[2]] == v && cells[w[3]] == v) {
        return w;
      }
    }
    return null;
  }

  int? get winner {
    final w = winningLine;
    return w == null ? null : cells[w.first];
  }

  bool get isOver => winner != null || filled == rows * cols;

  Map<String, Object?> toJson() => {'c': List.of(cells), 'last': lastMove};

  static ConnectFour? fromJson(Map<String, Object?> j) {
    try {
      final c = (j['c']! as List).cast<int>();
      if (c.length != rows * cols) return null;
      // Discs must rest on something.
      for (var r = 0; r < rows - 1; r++) {
        for (var col = 0; col < cols; col++) {
          if (c[r * cols + col] >= 0 && c[(r + 1) * cols + col] < 0) {
            return null;
          }
        }
      }
      return ConnectFour._(List.of(c), j['last'] as int?);
    } catch (_) {
      return null;
    }
  }

  // ---- computer -----------------------------------------------------------

  static const _order = [3, 2, 4, 1, 5, 0, 6];

  /// Best column for the side to move, searching [depth] plies.
  /// [noise] adds random mistakes (0 = none).
  int bestColumn({int depth = 6, double noise = 0, Random? rng}) {
    rng ??= Random();
    final legal = legalColumns;
    if (noise > 0 && rng.nextDouble() < noise) {
      return legal[rng.nextInt(legal.length)];
    }
    final me = turn;
    // Immediate win, then forced block.
    for (final side in [me, 1 - me]) {
      for (final c in legal) {
        final i = landingRow(c) * cols + c;
        cells[i] = side;
        final w = winner == side;
        cells[i] = -1;
        if (w) return c;
      }
    }
    var best = -1 << 30;
    var choice = legal.first;
    for (final c in _order.where(legal.contains)) {
      final i = drop(c)!;
      final v = -_negamax(depth - 1, -(1 << 30), 1 << 30);
      _undoDrop(i);
      if (v > best) {
        best = v;
        choice = c;
      }
    }
    return choice;
  }

  int _negamax(int depth, int alpha, int beta) {
    if (winner != null) return -100000 - depth; // the side that just moved won
    if (filled == rows * cols) return 0;
    if (depth == 0) return _evaluate(turn);
    var best = -1 << 30;
    for (final c in _order) {
      if (!canDrop(c)) continue;
      final i = drop(c)!;
      final v = -_negamax(depth - 1, -beta, -alpha);
      _undoDrop(i);
      if (v > best) best = v;
      if (best > alpha) alpha = best;
      if (alpha >= beta) break;
    }
    return best;
  }

  int _evaluate(int me) {
    var score = 0;
    for (var r = 0; r < rows; r++) {
      if (at(r, 3) == me) score += 3;
      if (at(r, 3) == 1 - me) score -= 3;
    }
    for (final w in windows) {
      var mine = 0, theirs = 0;
      for (final i in w) {
        final v = cells[i];
        if (v == me) mine++;
        if (v == 1 - me) theirs++;
      }
      if (theirs == 0) {
        score += switch (mine) {
          3 => 50,
          2 => 5,
          _ => 0,
        };
      } else if (mine == 0) {
        score -= switch (theirs) {
          3 => 60,
          2 => 5,
          _ => 0,
        };
      }
    }
    return score;
  }
}
