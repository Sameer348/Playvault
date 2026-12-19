/// Tic-Tac-Toe on an n × n board (n in a row wins). Pure Dart.
library;

import 'dart:math';

class TicTacToe {
  TicTacToe(this.n) : cells = List.filled(n * n, -1);
  TicTacToe._(this.n, this.cells);

  final int n;

  /// -1 empty, 0 = X, 1 = O.
  final List<int> cells;

  TicTacToe copy() => TicTacToe._(n, List.of(cells));

  int get filled => cells.where((c) => c >= 0).length;

  /// X always moves first.
  int get turn => filled.isEven ? 0 : 1;

  late final List<List<int>> lines = [
    for (var r = 0; r < n; r++) [for (var c = 0; c < n; c++) r * n + c],
    for (var c = 0; c < n; c++) [for (var r = 0; r < n; r++) r * n + c],
    [for (var k = 0; k < n; k++) k * n + k],
    [for (var k = 0; k < n; k++) k * n + (n - 1 - k)],
  ];

  /// The completed line, if any.
  List<int>? get winningLine {
    for (final l in lines) {
      final v = cells[l.first];
      if (v >= 0 && l.every((i) => cells[i] == v)) return l;
    }
    return null;
  }

  int? get winner {
    final l = winningLine;
    return l == null ? null : cells[l.first];
  }

  bool get isOver => winner != null || filled == n * n;

  List<int> get freeCells => [
    for (var i = 0; i < cells.length; i++)
      if (cells[i] < 0) i,
  ];

  bool place(int i) {
    if (isOver || i < 0 || i >= cells.length || cells[i] >= 0) return false;
    cells[i] = turn;
    return true;
  }

  Map<String, Object?> toJson() => {'n': n, 'c': List.of(cells)};

  static TicTacToe? fromJson(Map<String, Object?> j) {
    try {
      final n = j['n']! as int;
      final c = (j['c']! as List).cast<int>();
      if (c.length != n * n || c.any((v) => v < -1 || v > 1)) return null;
      final x = c.where((v) => v == 0).length,
          o = c.where((v) => v == 1).length;
      if (x != o && x != o + 1) return null;
      return TicTacToe._(n, List.of(c));
    } catch (_) {
      return null;
    }
  }
}

/// Computer player. [skill] 0..1 is the chance of playing the best move
/// (1 = never loses on 3 × 3).
class TicTacToeAi {
  TicTacToeAi({this.skill = 1, int? seed}) : _rng = Random(seed);
  final double skill;
  final Random _rng;

  int choose(TicTacToe g) {
    final free = g.freeCells;
    if (_rng.nextDouble() > skill) return free[_rng.nextInt(free.length)];
    final me = g.turn;
    // Win now, or block an immediate loss, before searching.
    for (final side in [me, 1 - me]) {
      for (final i in free) {
        final t = g.copy()..cells[i] = side;
        if (t.winner == side) return i;
      }
    }
    final depth = g.n == 3 ? 9 : 4;
    var best = -1 << 30;
    final bestMoves = <int>[];
    for (final i in _ordered(g, free)) {
      final t = g.copy()..cells[i] = me;
      final v = -_negamax(t, depth - 1, -(1 << 30), 1 << 30);
      if (v > best) {
        best = v;
        bestMoves
          ..clear()
          ..add(i);
      } else if (v == best) {
        bestMoves.add(i);
      }
    }
    return bestMoves[_rng.nextInt(bestMoves.length)];
  }

  /// Centre-first move order makes the pruning effective.
  List<int> _ordered(TicTacToe g, List<int> free) {
    final mid = (g.n - 1) / 2;
    return [...free]..sort((a, b) {
      double d(int i) => (i ~/ g.n - mid).abs() + (i % g.n - mid).abs();
      return d(a).compareTo(d(b));
    });
  }

  /// Score for the side to move.
  int _negamax(TicTacToe g, int depth, int alpha, int beta) {
    final w = g.winner;
    if (w != null) return -1000 - depth; // the previous mover won
    if (g.filled == g.n * g.n) return 0;
    if (depth == 0) return _eval(g);
    var best = -1 << 30;
    final me = g.turn;
    for (final i in _ordered(g, g.freeCells)) {
      g.cells[i] = me;
      final v = -_negamax(g, depth - 1, -beta, -alpha);
      g.cells[i] = -1;
      if (v > best) best = v;
      if (best > alpha) alpha = best;
      if (alpha >= beta) break;
    }
    return best;
  }

  /// Open lines weighted by how full they are, for the side to move.
  int _eval(TicTacToe g) {
    final me = g.turn;
    var score = 0;
    for (final l in g.lines) {
      var mine = 0, theirs = 0;
      for (final i in l) {
        if (g.cells[i] == me) mine++;
        if (g.cells[i] == 1 - me) theirs++;
      }
      if (theirs == 0) score += mine * mine;
      if (mine == 0) score -= theirs * theirs;
    }
    return score;
  }
}
