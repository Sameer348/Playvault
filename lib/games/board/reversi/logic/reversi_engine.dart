/// Reversi (Othello rules) on an 8 × 8 board. Pure Dart.
library;

import 'dart:math';

class Reversi {
  Reversi() : cells = List.filled(64, -1), turn = 0 {
    // Dark (0) moves first; standard centre start.
    cells[27] = 1;
    cells[28] = 0;
    cells[35] = 0;
    cells[36] = 1;
  }

  Reversi._(this.cells, this.turn, this.lastMove, this.passed);

  /// -1 empty, 0 dark (moves first), 1 light.
  final List<int> cells;
  int turn;
  int? lastMove;

  /// The previous player had no move and passed.
  bool passed = false;

  Reversi copy() => Reversi._(List.of(cells), turn, lastMove, passed);

  static const _dirs = [
    (-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1), //
  ];

  /// Discs [side] would flip by playing at [i] (empty when illegal).
  List<int> flipsFor(int i, [int? side]) {
    final me = side ?? turn;
    if (cells[i] >= 0) return const [];
    final r0 = i ~/ 8, c0 = i % 8;
    final out = <int>[];
    for (final (dr, dc) in _dirs) {
      final run = <int>[];
      var r = r0 + dr, c = c0 + dc;
      while (r >= 0 && r < 8 && c >= 0 && c < 8 && cells[r * 8 + c] == 1 - me) {
        run.add(r * 8 + c);
        r += dr;
        c += dc;
      }
      if (run.isNotEmpty &&
          r >= 0 &&
          r < 8 &&
          c >= 0 &&
          c < 8 &&
          cells[r * 8 + c] == me) {
        out.addAll(run);
      }
    }
    return out;
  }

  List<int> legalMoves([int? side]) => [
    for (var i = 0; i < 64; i++)
      if (cells[i] < 0 && flipsFor(i, side).isNotEmpty) i,
  ];

  bool get isOver => legalMoves(0).isEmpty && legalMoves(1).isEmpty;

  int count(int side) => cells.where((v) => v == side).length;

  int? get winner {
    if (!isOver) return null;
    final d = count(0), l = count(1);
    return d == l ? null : (d > l ? 0 : 1);
  }

  /// Plays at [i]; returns the flipped discs, or null when illegal.
  /// When the opponent then has no move, the turn stays (they pass).
  List<int>? play(int i) {
    final f = flipsFor(i);
    if (f.isEmpty) return null;
    cells[i] = turn;
    for (final k in f) {
      cells[k] = turn;
    }
    lastMove = i;
    turn = 1 - turn;
    passed = false;
    if (legalMoves().isEmpty && !isOver) {
      turn = 1 - turn;
      passed = true;
    }
    return f;
  }

  Map<String, Object?> toJson() => {
    'c': List.of(cells),
    't': turn,
    'last': lastMove,
    'pass': passed,
  };

  static Reversi? fromJson(Map<String, Object?> j) {
    try {
      final c = (j['c']! as List).cast<int>();
      final t = j['t']! as int;
      if (c.length != 64 || (t != 0 && t != 1)) return null;
      if (c.any((v) => v < -1 || v > 1)) return null;
      return Reversi._(
        List.of(c),
        t,
        j['last'] as int?,
        (j['pass'] as bool?) ?? false,
      );
    } catch (_) {
      return null;
    }
  }

  // ---- computer -----------------------------------------------------------

  static const _weights = [
    120, -20, 20, 5, 5, 20, -20, 120, //
    -20, -40, -5, -5, -5, -5, -40, -20,
    20, -5, 15, 3, 3, 15, -5, 20,
    5, -5, 3, 3, 3, 3, -5, 5,
    5, -5, 3, 3, 3, 3, -5, 5,
    20, -5, 15, 3, 3, 15, -5, 20,
    -20, -40, -5, -5, -5, -5, -40, -20,
    120, -20, 20, 5, 5, 20, -20, 120,
  ];

  int _evaluate(int me) {
    if (isOver) {
      final d = count(me) - count(1 - me);
      return d * 10000;
    }
    var pos = 0;
    for (var i = 0; i < 64; i++) {
      if (cells[i] == me) pos += _weights[i];
      if (cells[i] == 1 - me) pos -= _weights[i];
    }
    final mob = legalMoves(me).length - legalMoves(1 - me).length;
    return pos + mob * 8;
  }

  /// Best move for the side to move. [noise] = chance of a random move.
  int bestMove({int depth = 4, double noise = 0, Random? rng}) {
    rng ??= Random();
    final moves = legalMoves();
    if (noise > 0 && rng.nextDouble() < noise) {
      return moves[rng.nextInt(moves.length)];
    }
    final me = turn;
    var best = -1 << 40;
    final bestMoves = <int>[];
    for (final m in _sorted(moves)) {
      final t = copy()..play(m);
      final v = t._search(depth - 1, -(1 << 40), 1 << 40, me);
      if (v > best) {
        best = v;
        bestMoves
          ..clear()
          ..add(m);
      } else if (v == best) {
        bestMoves.add(m);
      }
    }
    return bestMoves[rng.nextInt(bestMoves.length)];
  }

  List<int> _sorted(List<int> moves) =>
      [...moves]..sort((a, b) => _weights[b].compareTo(_weights[a]));

  /// Alpha-beta from [me]'s point of view (handles passes via [turn]).
  int _search(int depth, int alpha, int beta, int me) {
    if (depth == 0 || isOver) return _evaluate(me);
    final moves = _sorted(legalMoves());
    if (turn == me) {
      var v = -1 << 40;
      for (final m in moves) {
        final t = copy()..play(m);
        v = max(v, t._search(depth - 1, alpha, beta, me));
        alpha = max(alpha, v);
        if (alpha >= beta) break;
      }
      return v;
    }
    var v = 1 << 40;
    for (final m in moves) {
      final t = copy()..play(m);
      v = min(v, t._search(depth - 1, alpha, beta, me));
      beta = min(beta, v);
      if (alpha >= beta) break;
    }
    return v;
  }
}
