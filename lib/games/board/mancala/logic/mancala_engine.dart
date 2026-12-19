/// Mancala (Kalah rules). Pure Dart.
///
/// Pits 0–5 belong to player 0 (store 6); pits 7–12 to player 1 (store 13).
/// Seeds are sown counter-clockwise, skipping the opponent's store. Ending
/// in your own store earns another turn; ending in an empty pit of your own
/// captures it and the seeds opposite. When one side runs out, the other
/// side keeps what is left in its pits.
library;

import 'dart:math';

class Mancala {
  Mancala({int seeds = 4}) : pits = List.filled(14, seeds) {
    pits[6] = 0;
    pits[13] = 0;
  }

  Mancala._(this.pits, this.turn, this.last);

  final List<int> pits;
  int turn = 0;

  /// Last pit sown into by the latest move.
  int? last;

  Mancala copy() => Mancala._(List.of(pits), turn, last);

  static int storeOf(int side) => side == 0 ? 6 : 13;
  static bool ownsPit(int side, int pit) =>
      side == 0 ? pit >= 0 && pit <= 5 : pit >= 7 && pit <= 12;
  static int opposite(int pit) => 12 - pit;

  int store(int side) => pits[storeOf(side)];

  List<int> legalMoves([int? side]) {
    final s = side ?? turn;
    final base = s == 0 ? 0 : 7;
    return [
      for (var i = base; i < base + 6; i++)
        if (pits[i] > 0) i,
    ];
  }

  bool _sideEmpty(int side) => legalMoves(side).isEmpty;
  bool get isOver => _sideEmpty(0) || _sideEmpty(1);

  int? get winner {
    if (!isOver) return null;
    final a = store(0) + _rest(0), b = store(1) + _rest(1);
    return a == b ? null : (a > b ? 0 : 1);
  }

  int _rest(int side) {
    final base = side == 0 ? 0 : 7;
    var n = 0;
    for (var i = base; i < base + 6; i++) {
      n += pits[i];
    }
    return n;
  }

  /// Final totals (stores plus what is left on each side).
  (int, int) get totals => (store(0) + _rest(0), store(1) + _rest(1));

  /// Sows from [pit]. Returns the pits sown into (in order), or null when
  /// the move is not legal. Captures are applied; the turn passes unless
  /// the last seed landed in the mover's store. When the game ends the
  /// remaining seeds are swept into their owners' stores.
  List<int>? play(int pit) {
    if (!ownsPit(turn, pit) || pits[pit] == 0 || isOver) return null;
    var seeds = pits[pit];
    pits[pit] = 0;
    final path = <int>[];
    var at = pit;
    final skip = storeOf(1 - turn);
    while (seeds > 0) {
      at = (at + 1) % 14;
      if (at == skip) continue;
      pits[at]++;
      seeds--;
      path.add(at);
    }
    last = at;
    final mine = storeOf(turn);
    if (at != mine &&
        ownsPit(turn, at) &&
        pits[at] == 1 &&
        pits[opposite(at)] > 0) {
      pits[mine] += pits[at] + pits[opposite(at)];
      pits[at] = 0;
      pits[opposite(at)] = 0;
    }
    if (at != mine) turn = 1 - turn;
    if (isOver) _sweep();
    return path;
  }

  void _sweep() {
    for (final side in [0, 1]) {
      final base = side == 0 ? 0 : 7;
      for (var i = base; i < base + 6; i++) {
        pits[storeOf(side)] += pits[i];
        pits[i] = 0;
      }
    }
  }

  // ---- computer -----------------------------------------------------------

  int bestMove({int depth = 6, double noise = 0, Random? rng}) {
    rng ??= Random();
    final moves = legalMoves();
    if (noise > 0 && rng.nextDouble() < noise) {
      return moves[rng.nextInt(moves.length)];
    }
    final me = turn;
    var best = -1 << 30;
    final bestMoves = <int>[];
    for (final m in moves) {
      final t = copy()..play(m);
      final v = t._search(depth - 1, -(1 << 30), 1 << 30, me);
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

  /// Minimax from [me]'s point of view; extra turns keep the same player.
  int _search(int depth, int alpha, int beta, int me) {
    if (depth <= 0 || isOver) {
      return (store(me) + _rest(me)) -
          (store(1 - me) + _rest(1 - me)) +
          (store(me) - store(1 - me));
    }
    final maximising = turn == me;
    var v = maximising ? -(1 << 30) : 1 << 30;
    for (final m in legalMoves()) {
      final t = copy()..play(m);
      final r = t._search(depth - 1, alpha, beta, me);
      if (maximising) {
        v = max(v, r);
        alpha = max(alpha, v);
      } else {
        v = min(v, r);
        beta = min(beta, v);
      }
      if (alpha >= beta) break;
    }
    return v;
  }

  Map<String, Object?> toJson() => {
    'p': List.of(pits),
    't': turn,
    'last': last,
  };

  static Mancala? fromJson(Map<String, Object?> j) {
    try {
      final p = (j['p']! as List).cast<int>();
      final t = j['t']! as int;
      if (p.length != 14 || p.any((x) => x < 0) || (t != 0 && t != 1)) {
        return null;
      }
      return Mancala._(List.of(p), t, j['last'] as int?);
    } catch (_) {
      return null;
    }
  }
}
