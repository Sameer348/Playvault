/// Checkers (American / English draughts) on an 8 × 8 board. Pure Dart.
///
/// Captures are compulsory and a jump must continue while it can. Men move
/// forward only; kings move one square in any diagonal direction. A man
/// reaching the far row is crowned and its turn ends.
library;

import 'dart:math';

class CheckersMove {
  const CheckersMove(this.path, this.captured);

  /// Squares visited, starting with the piece's square.
  final List<int> path;
  final List<int> captured;

  int get from => path.first;
  int get to => path.last;
  bool get isCapture => captured.isNotEmpty;

  @override
  String toString() => 'Move(${path.join('-')})';
}

class Checkers {
  Checkers() : cells = List.filled(64, -1) {
    for (var i = 0; i < 64; i++) {
      if (!isDark(i)) continue;
      final r = i ~/ 8;
      if (r < 3) cells[i] = 1; // light men at the top
      if (r > 4) cells[i] = 0; // dark men at the bottom, moving up
    }
  }

  Checkers._(this.cells, this.turn, this.quiet, this.lastMove);

  /// -1 empty; 0 dark man, 1 light man, 2 dark king, 3 light king.
  final List<int> cells;

  /// Dark (0) moves first.
  int turn = 0;

  /// Plies since the last capture or a man moving (draw at [drawPlies]).
  int quiet = 0;
  List<int>? lastMove;

  static const drawPlies = 80;

  Checkers copy() => Checkers._(
    List.of(cells),
    turn,
    quiet,
    lastMove == null ? null : List.of(lastMove!),
  );

  static bool isDark(int i) => (i ~/ 8 + i % 8).isOdd;
  static int sideOf(int v) => v % 2;
  static bool isKing(int v) => v >= 2;

  int count(int side) => cells.where((v) => v >= 0 && sideOf(v) == side).length;

  List<(int, int)> _dirs(int v) {
    if (isKing(v)) return const [(-1, -1), (-1, 1), (1, -1), (1, 1)];
    return sideOf(v) == 0 ? const [(-1, -1), (-1, 1)] : const [(1, -1), (1, 1)];
  }

  static int? _at(int r, int c) =>
      (r < 0 || r > 7 || c < 0 || c > 7) ? null : r * 8 + c;

  /// All legal moves for the side to move (captures only, when any exist).
  List<CheckersMove> legalMoves() {
    final jumps = <CheckersMove>[];
    final steps = <CheckersMove>[];
    for (var i = 0; i < 64; i++) {
      final v = cells[i];
      if (v < 0 || sideOf(v) != turn) continue;
      _jumpsFrom(i, v, [i], [], jumps);
      if (jumps.isNotEmpty) continue;
      for (final (dr, dc) in _dirs(v)) {
        final t = _at(i ~/ 8 + dr, i % 8 + dc);
        if (t != null && cells[t] < 0) {
          steps.add(CheckersMove([i, t], const []));
        }
      }
    }
    return jumps.isNotEmpty ? jumps : steps;
  }

  List<CheckersMove> movesFrom(int square) =>
      legalMoves().where((m) => m.from == square).toList();

  void _jumpsFrom(
    int at,
    int v,
    List<int> path,
    List<int> taken,
    List<CheckersMove> out,
  ) {
    var extended = false;
    for (final (dr, dc) in _dirs(v)) {
      final mid = _at(at ~/ 8 + dr, at % 8 + dc);
      final land = _at(at ~/ 8 + dr * 2, at % 8 + dc * 2);
      if (mid == null || land == null) continue;
      final m = cells[mid];
      if (m < 0 || sideOf(m) == sideOf(v) || taken.contains(mid)) continue;
      // The moving piece has left its start square.
      if (cells[land] >= 0 && land != path.first) continue;
      extended = true;
      final crowned = !isKing(v) && _farRow(v, land);
      if (crowned) {
        // Crowning ends the move.
        out.add(CheckersMove([...path, land], [...taken, mid]));
      } else {
        _jumpsFrom(land, v, [...path, land], [...taken, mid], out);
      }
    }
    if (!extended && taken.isNotEmpty) out.add(CheckersMove(path, taken));
  }

  static bool _farRow(int v, int square) =>
      sideOf(v) == 0 ? square ~/ 8 == 0 : square ~/ 8 == 7;

  void apply(CheckersMove m) {
    var v = cells[m.from];
    cells[m.from] = -1;
    for (final c in m.captured) {
      cells[c] = -1;
    }
    final man = !isKing(v);
    if (man && _farRow(v, m.to)) v += 2;
    cells[m.to] = v;
    quiet = (m.isCapture || man) ? 0 : quiet + 1;
    lastMove = m.path;
    turn = 1 - turn;
  }

  bool get isDraw => quiet >= drawPlies;
  bool get isOver => isDraw || legalMoves().isEmpty;

  /// The side that cannot move loses.
  int? get winner {
    if (isDraw) return null;
    return legalMoves().isEmpty ? 1 - turn : null;
  }

  Map<String, Object?> toJson() => {
    'c': List.of(cells),
    't': turn,
    'q': quiet,
    'last': lastMove,
  };

  static Checkers? fromJson(Map<String, Object?> j) {
    try {
      final c = (j['c']! as List).cast<int>();
      final t = j['t']! as int;
      if (c.length != 64 || (t != 0 && t != 1)) return null;
      for (var i = 0; i < 64; i++) {
        if (c[i] < -1 || c[i] > 3) return null;
        if (c[i] >= 0 && !isDark(i)) return null;
      }
      return Checkers._(
        List.of(c),
        t,
        (j['q'] as int?) ?? 0,
        (j['last'] as List?)?.cast<int>(),
      );
    } catch (_) {
      return null;
    }
  }

  // ---- computer -----------------------------------------------------------

  int _evaluate(int me) {
    var s = 0;
    for (var i = 0; i < 64; i++) {
      final v = cells[i];
      if (v < 0) continue;
      final r = i ~/ 8, c = i % 8;
      var w = isKing(v) ? 175 : 100;
      if (!isKing(v)) {
        // Advancing men are worth a little more; edges are safe.
        w += (sideOf(v) == 0 ? 7 - r : r) * 3;
      }
      if (c == 0 || c == 7) w += 4;
      s += sideOf(v) == me ? w : -w;
    }
    return s;
  }

  CheckersMove bestMove({int depth = 5, double noise = 0, Random? rng}) {
    rng ??= Random();
    final moves = legalMoves();
    if (noise > 0 && rng.nextDouble() < noise) {
      return moves[rng.nextInt(moves.length)];
    }
    final me = turn;
    var best = -1 << 30;
    final bestMoves = <CheckersMove>[];
    for (final m in moves) {
      final t = copy()..apply(m);
      final v = -t._negamax(depth - 1, -(1 << 30), 1 << 30);
      if (v > best) {
        best = v;
        bestMoves
          ..clear()
          ..add(m);
      } else if (v == best) {
        bestMoves.add(m);
      }
    }
    assert(me == turn);
    return bestMoves[rng.nextInt(bestMoves.length)];
  }

  int _negamax(int depth, int alpha, int beta) {
    if (isDraw) return 0;
    final moves = legalMoves();
    if (moves.isEmpty) return -100000 - depth;
    // Keep searching through forced captures so trades are seen through.
    if (depth <= 0 && !moves.first.isCapture) return _evaluate(turn);
    if (depth < -6) return _evaluate(turn);
    var best = -1 << 30;
    for (final m in moves) {
      final t = copy()..apply(m);
      final v = -t._negamax(depth - 1, -beta, -alpha);
      if (v > best) best = v;
      if (best > alpha) alpha = best;
      if (alpha >= beta) break;
    }
    return best;
  }
}
