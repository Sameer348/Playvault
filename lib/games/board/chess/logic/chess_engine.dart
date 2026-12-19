/// Chess with the full rules: castling, en passant, promotion, check,
/// checkmate, stalemate, the fifty-move rule, threefold repetition and
/// insufficient material. Pure Dart.
///
/// Squares run 0 = a8 … 63 = h1 (row 0 is rank 8). Pieces are signed ints:
/// white positive, black negative; 1 pawn, 2 knight, 3 bishop, 4 rook,
/// 5 queen, 6 king.
library;

import 'dart:math';

const pawn = 1, knight = 2, bishop = 3, rook = 4, queen = 5, king = 6;

class ChessMove {
  const ChessMove(
    this.from,
    this.to, {
    this.promo = 0,
    this.castle = false,
    this.enPassant = false,
    this.capture = 0,
  });

  final int from;
  final int to;

  /// Piece type a pawn becomes (0 if none).
  final int promo;
  final bool castle;
  final bool enPassant;

  /// Type of the captured piece (0 if none).
  final int capture;

  static String sq(int s) => '${String.fromCharCode(97 + s % 8)}${8 - s ~/ 8}';

  String get uci =>
      '${sq(from)}${sq(to)}${promo == 0 ? '' : 'nbrq'[promo - 2]}';

  @override
  bool operator ==(Object other) =>
      other is ChessMove &&
      other.from == from &&
      other.to == to &&
      other.promo == promo;

  @override
  int get hashCode => Object.hash(from, to, promo);

  @override
  String toString() => uci;
}

enum ChessResult {
  none,
  checkmate,
  stalemate,
  fiftyMoves,
  repetition,
  material,
}

class Chess {
  Chess() : b = List.filled(64, 0), keys = [] {
    const back = [rook, knight, bishop, queen, king, bishop, knight, rook];
    for (var c = 0; c < 8; c++) {
      b[c] = -back[c];
      b[8 + c] = -pawn;
      b[48 + c] = pawn;
      b[56 + c] = back[c];
    }
    keys.add(key);
  }

  Chess._(
    this.b,
    this.turn,
    this.castling,
    this.ep,
    this.half,
    this.full,
    this.keys,
    this.lastMove,
  );

  /// Board, 0 = a8.
  final List<int> b;

  /// 0 white, 1 black.
  int turn = 0;

  /// Bits: 1 white king side, 2 white queen side, 4 black king side,
  /// 8 black queen side.
  int castling = 15;

  /// En-passant target square or -1.
  int ep = -1;

  /// Half-moves since the last capture or pawn move.
  int half = 0;
  int full = 1;

  /// Position keys since the game began (for repetition).
  final List<String> keys;
  ChessMove? lastMove;

  Chess copy({bool history = true}) => Chess._(
    List.of(b),
    turn,
    castling,
    ep,
    half,
    full,
    history ? List.of(keys) : <String>[],
    lastMove,
  );

  int get _sign => turn == 0 ? 1 : -1;
  static int sideOf(int piece) => piece > 0 ? 0 : 1;

  String get key => '${b.join(',')}|$turn|$castling|$ep';

  // ---- FEN (tests and debugging) -------------------------------------------

  static Chess fromFen(String fen) {
    final parts = fen.trim().split(RegExp(r'\s+'));
    final g = Chess();
    g.b.fillRange(0, 64, 0);
    var s = 0;
    const types = {
      'p': pawn,
      'n': knight,
      'b': bishop,
      'r': rook,
      'q': queen,
      'k': king,
    };
    for (final ch in parts[0].split('')) {
      if (ch == '/') continue;
      final n = int.tryParse(ch);
      if (n != null) {
        s += n;
      } else {
        final t = types[ch.toLowerCase()]!;
        g.b[s++] = ch == ch.toUpperCase() ? t : -t;
      }
    }
    g.turn = parts[1] == 'w' ? 0 : 1;
    g.castling = 0;
    if (parts[2].contains('K')) g.castling |= 1;
    if (parts[2].contains('Q')) g.castling |= 2;
    if (parts[2].contains('k')) g.castling |= 4;
    if (parts[2].contains('q')) g.castling |= 8;
    g.ep = parts[3] == '-'
        ? -1
        : (8 - int.parse(parts[3][1])) * 8 + parts[3].codeUnitAt(0) - 97;
    g.half = parts.length > 4 ? int.parse(parts[4]) : 0;
    g.full = parts.length > 5 ? int.parse(parts[5]) : 1;
    g.keys
      ..clear()
      ..add(g.key);
    return g;
  }

  // ---- attacks --------------------------------------------------------------

  static const _knightD = [
    (-2, -1), (-2, 1), (-1, -2), (-1, 2), (1, -2), (1, 2), (2, -1), (2, 1), //
  ];
  static const _kingD = [
    (-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1), //
  ];
  static const _diag = [(-1, -1), (-1, 1), (1, -1), (1, 1)];
  static const _ortho = [(-1, 0), (1, 0), (0, -1), (0, 1)];

  static int _sq(int r, int c) =>
      (r < 0 || r > 7 || c < 0 || c > 7) ? -1 : r * 8 + c;

  /// Whether [side] attacks square [s].
  bool attacked(int s, int side) {
    final r = s ~/ 8, c = s % 8;
    final sg = side == 0 ? 1 : -1;
    // Pawns: a white pawn attacks upwards (towards row 0).
    final pr = r + (side == 0 ? 1 : -1);
    for (final dc in const [-1, 1]) {
      final t = _sq(pr, c + dc);
      if (t >= 0 && b[t] == sg * pawn) return true;
    }
    for (final (dr, dc) in _knightD) {
      final t = _sq(r + dr, c + dc);
      if (t >= 0 && b[t] == sg * knight) return true;
    }
    for (final (dr, dc) in _kingD) {
      final t = _sq(r + dr, c + dc);
      if (t >= 0 && b[t] == sg * king) return true;
    }
    for (final (dirs, a, q) in [
      (_diag, bishop, queen),
      (_ortho, rook, queen),
    ]) {
      for (final (dr, dc) in dirs) {
        var rr = r + dr, cc = c + dc;
        while (true) {
          final t = _sq(rr, cc);
          if (t < 0) break;
          final v = b[t];
          if (v != 0) {
            if (v == sg * a || v == sg * q) return true;
            break;
          }
          rr += dr;
          cc += dc;
        }
      }
    }
    return false;
  }

  int kingSquare(int side) => b.indexOf(side == 0 ? king : -king);

  bool inCheck([int? side]) {
    final s = side ?? turn;
    final k = kingSquare(s);
    return k >= 0 && attacked(k, 1 - s);
  }

  // ---- move generation ------------------------------------------------------

  List<ChessMove> _pseudo({bool capturesOnly = false}) {
    final out = <ChessMove>[];
    final sg = _sign;
    for (var s = 0; s < 64; s++) {
      final v = b[s];
      if (v == 0 || (v > 0) != (sg > 0)) continue;
      final t = v.abs(), r = s ~/ 8, c = s % 8;
      if (t == pawn) {
        final dir = -sg, start = sg > 0 ? 6 : 1, last = sg > 0 ? 0 : 7;
        void add(int to, {int cap = 0, bool ep = false}) {
          if (to ~/ 8 == last) {
            for (final p in const [queen, knight, rook, bishop]) {
              out.add(ChessMove(s, to, promo: p, capture: cap));
            }
          } else {
            out.add(ChessMove(s, to, capture: cap, enPassant: ep));
          }
        }

        final one = _sq(r + dir, c);
        if (!capturesOnly && one >= 0 && b[one] == 0) {
          add(one);
          final two = _sq(r + 2 * dir, c);
          if (r == start && b[two] == 0) add(two);
        } else if (capturesOnly &&
            one >= 0 &&
            b[one] == 0 &&
            one ~/ 8 == last) {
          add(one); // promotions are worth searching
        }
        for (final dc in const [-1, 1]) {
          final to = _sq(r + dir, c + dc);
          if (to < 0) continue;
          if (b[to] != 0 && (b[to] > 0) != (sg > 0)) add(to, cap: b[to].abs());
          if (to == ep) add(to, cap: pawn, ep: true);
        }
        continue;
      }
      if (t == knight || t == king) {
        for (final (dr, dc) in t == knight ? _knightD : _kingD) {
          final to = _sq(r + dr, c + dc);
          if (to < 0) continue;
          final w = b[to];
          if (w == 0 && !capturesOnly) out.add(ChessMove(s, to));
          if (w != 0 && (w > 0) != (sg > 0)) {
            out.add(ChessMove(s, to, capture: w.abs()));
          }
        }
        if (t == king && !capturesOnly) _castles(s, out);
        continue;
      }
      final dirs = t == bishop
          ? _diag
          : t == rook
          ? _ortho
          : [..._diag, ..._ortho];
      for (final (dr, dc) in dirs) {
        var rr = r + dr, cc = c + dc;
        while (true) {
          final to = _sq(rr, cc);
          if (to < 0) break;
          final w = b[to];
          if (w == 0) {
            if (!capturesOnly) out.add(ChessMove(s, to));
          } else {
            if ((w > 0) != (sg > 0)) {
              out.add(ChessMove(s, to, capture: w.abs()));
            }
            break;
          }
          rr += dr;
          cc += dc;
        }
      }
    }
    return out;
  }

  void _castles(int s, List<ChessMove> out) {
    final white = turn == 0;
    final home = white ? 60 : 4;
    if (s != home) return;
    final ks = white ? 1 : 4, qs = white ? 2 : 8;
    final opp = 1 - turn, rk = white ? rook : -rook;
    if (castling & ks != 0 &&
        b[home + 1] == 0 &&
        b[home + 2] == 0 &&
        b[home + 3] == rk &&
        !attacked(home, opp) &&
        !attacked(home + 1, opp) &&
        !attacked(home + 2, opp)) {
      out.add(ChessMove(home, home + 2, castle: true));
    }
    if (castling & qs != 0 &&
        b[home - 1] == 0 &&
        b[home - 2] == 0 &&
        b[home - 3] == 0 &&
        b[home - 4] == rk &&
        !attacked(home, opp) &&
        !attacked(home - 1, opp) &&
        !attacked(home - 2, opp)) {
      out.add(ChessMove(home, home - 2, castle: true));
    }
  }

  List<ChessMove> legalMoves({bool capturesOnly = false}) {
    final me = turn;
    return [
      for (final m in _pseudo(capturesOnly: capturesOnly))
        if (!(copy(history: false).._make(m)).inCheck(me)) m,
    ];
  }

  List<ChessMove> movesFrom(int s) =>
      legalMoves().where((m) => m.from == s).toList();

  // ---- making moves ----------------------------------------------------------

  void _make(ChessMove m) {
    final v = b[m.from];
    final t = v.abs();
    final captured = b[m.to] != 0 || m.enPassant;
    if (m.enPassant) b[(m.from ~/ 8) * 8 + m.to % 8] = 0;
    b[m.to] = m.promo != 0 ? m.promo * (v > 0 ? 1 : -1) : v;
    b[m.from] = 0;
    if (m.castle) {
      final kingSide = m.to > m.from;
      final rFrom = kingSide ? m.from + 3 : m.from - 4;
      final rTo = kingSide ? m.from + 1 : m.from - 1;
      b[rTo] = b[rFrom];
      b[rFrom] = 0;
    }
    if (t == king) castling &= turn == 0 ? ~3 : ~12;
    for (final s in [m.from, m.to]) {
      if (s == 63) castling &= ~1;
      if (s == 56) castling &= ~2;
      if (s == 7) castling &= ~4;
      if (s == 0) castling &= ~8;
    }
    ep = (t == pawn && (m.to - m.from).abs() == 16) ? (m.from + m.to) ~/ 2 : -1;
    half = (t == pawn || captured) ? 0 : half + 1;
    if (turn == 1) full++;
    turn = 1 - turn;
    lastMove = m;
  }

  /// Plays a legal move; returns false when it is not legal.
  bool play(ChessMove m) {
    final legal = legalMoves();
    final i = legal.indexOf(m);
    if (i < 0) return false;
    _make(legal[i]);
    keys.add(key);
    return true;
  }

  // ---- end of game ----------------------------------------------------------

  bool get _insufficient {
    final rest = [
      for (final v in b)
        if (v != 0 && v.abs() != king) v,
    ];
    if (rest.isEmpty) return true;
    if (rest.length == 1 &&
        (rest[0].abs() == knight || rest[0].abs() == bishop)) {
      return true;
    }
    return false;
  }

  ChessResult get result {
    if (legalMoves().isEmpty) {
      return inCheck() ? ChessResult.checkmate : ChessResult.stalemate;
    }
    if (half >= 100) return ChessResult.fiftyMoves;
    if (keys.isNotEmpty && keys.where((k) => k == keys.last).length >= 3) {
      return ChessResult.repetition;
    }
    if (_insufficient) return ChessResult.material;
    return ChessResult.none;
  }

  bool get isOver => result != ChessResult.none;

  /// 0 or 1 after checkmate; null otherwise.
  int? get winner => result == ChessResult.checkmate ? 1 - turn : null;

  /// Material each side has taken, in pawns (for the HUD).
  int material(int side) {
    const worth = [0, 1, 3, 3, 5, 9, 0];
    var s = 0;
    for (final v in b) {
      if (v != 0 && sideOf(v) == side) s += worth[v.abs()];
    }
    return s;
  }

  // ---- persistence ------------------------------------------------------------

  Map<String, Object?> toJson() => {
    'b': List.of(b),
    't': turn,
    'c': castling,
    'ep': ep,
    'h': half,
    'f': full,
    'k': keys.length > 120 ? keys.sublist(keys.length - 120) : List.of(keys),
    'm': lastMove == null
        ? null
        : [lastMove!.from, lastMove!.to, lastMove!.promo],
  };

  static Chess? fromJson(Map<String, Object?> j) {
    try {
      final b = (j['b']! as List).cast<int>();
      final t = j['t']! as int;
      if (b.length != 64 || (t != 0 && t != 1)) return null;
      if (b.any((v) => v.abs() > 6)) return null;
      if (b.where((v) => v == king).length != 1) return null;
      if (b.where((v) => v == -king).length != 1) return null;
      final m = (j['m'] as List?)?.cast<int>();
      return Chess._(
        List.of(b),
        t,
        j['c']! as int,
        j['ep']! as int,
        j['h']! as int,
        j['f']! as int,
        (j['k'] as List? ?? const []).cast<String>().toList(),
        m == null ? null : ChessMove(m[0], m[1], promo: m[2]),
      );
    } catch (_) {
      return null;
    }
  }

  // ---- computer -----------------------------------------------------------------

  static const _value = [0, 100, 320, 330, 500, 900, 0];

  // Piece-square tables from white's point of view (row 0 = rank 8).
  static const _pst = <int, List<int>>{
    pawn: [
      0, 0, 0, 0, 0, 0, 0, 0, //
      50, 50, 50, 50, 50, 50, 50, 50,
      10, 10, 20, 30, 30, 20, 10, 10,
      5, 5, 10, 25, 25, 10, 5, 5,
      0, 0, 0, 20, 20, 0, 0, 0,
      5, -5, -10, 0, 0, -10, -5, 5,
      5, 10, 10, -20, -20, 10, 10, 5,
      0, 0, 0, 0, 0, 0, 0, 0,
    ],
    knight: [
      -50, -40, -30, -30, -30, -30, -40, -50, //
      -40, -20, 0, 0, 0, 0, -20, -40,
      -30, 0, 10, 15, 15, 10, 0, -30,
      -30, 5, 15, 20, 20, 15, 5, -30,
      -30, 0, 15, 20, 20, 15, 0, -30,
      -30, 5, 10, 15, 15, 10, 5, -30,
      -40, -20, 0, 5, 5, 0, -20, -40,
      -50, -40, -30, -30, -30, -30, -40, -50,
    ],
    bishop: [
      -20, -10, -10, -10, -10, -10, -10, -20, //
      -10, 0, 0, 0, 0, 0, 0, -10,
      -10, 0, 5, 10, 10, 5, 0, -10,
      -10, 5, 5, 10, 10, 5, 5, -10,
      -10, 0, 10, 10, 10, 10, 0, -10,
      -10, 10, 10, 10, 10, 10, 10, -10,
      -10, 5, 0, 0, 0, 0, 5, -10,
      -20, -10, -10, -10, -10, -10, -10, -20,
    ],
    rook: [
      0, 0, 0, 0, 0, 0, 0, 0, //
      5, 10, 10, 10, 10, 10, 10, 5,
      -5, 0, 0, 0, 0, 0, 0, -5,
      -5, 0, 0, 0, 0, 0, 0, -5,
      -5, 0, 0, 0, 0, 0, 0, -5,
      -5, 0, 0, 0, 0, 0, 0, -5,
      -5, 0, 0, 0, 0, 0, 0, -5,
      0, 0, 0, 5, 5, 0, 0, 0,
    ],
    queen: [
      -20, -10, -10, -5, -5, -10, -10, -20, //
      -10, 0, 0, 0, 0, 0, 0, -10,
      -10, 0, 5, 5, 5, 5, 0, -10,
      -5, 0, 5, 5, 5, 5, 0, -5,
      0, 0, 5, 5, 5, 5, 0, -5,
      -10, 5, 5, 5, 5, 5, 0, -10,
      -10, 0, 5, 0, 0, 0, 0, -10,
      -20, -10, -10, -5, -5, -10, -10, -20,
    ],
    king: [
      -30, -40, -40, -50, -50, -40, -40, -30, //
      -30, -40, -40, -50, -50, -40, -40, -30,
      -30, -40, -40, -50, -50, -40, -40, -30,
      -30, -40, -40, -50, -50, -40, -40, -30,
      -20, -30, -30, -40, -40, -30, -30, -20,
      -10, -20, -20, -20, -20, -20, -20, -10,
      20, 20, 0, 0, 0, 0, 20, 20,
      20, 30, 10, 0, 0, 10, 30, 20,
    ],
  };

  /// Score for the side to move.
  int _evaluate() {
    var s = 0;
    for (var i = 0; i < 64; i++) {
      final v = b[i];
      if (v == 0) continue;
      final t = v.abs();
      // Black reads the table mirrored top to bottom.
      final idx = v > 0 ? i : (7 - i ~/ 8) * 8 + i % 8;
      final w = _value[t] + _pst[t]![idx];
      s += v > 0 ? w : -w;
    }
    return turn == 0 ? s : -s;
  }

  static int _order(ChessMove m) =>
      (m.capture == 0 ? 0 : 10 * _value[m.capture]) +
      (m.promo == queen ? 800 : 0);

  ChessMove bestMove({int depth = 3, double noise = 0, Random? rng}) {
    rng ??= Random();
    final moves = legalMoves();
    if (noise > 0 && rng.nextDouble() < noise) {
      return moves[rng.nextInt(moves.length)];
    }
    moves.sort((a, c) => _order(c).compareTo(_order(a)));
    var best = -1 << 30;
    final bestMoves = <ChessMove>[];
    var alpha = -(1 << 30);
    for (final m in moves) {
      final t = copy(history: false).._make(m);
      // The +1 keeps equally good moves, so the choice can vary.
      final v = -t._negamax(depth - 1, -(1 << 30), -alpha + 1, 1);
      if (v > best) {
        best = v;
        bestMoves
          ..clear()
          ..add(m);
      } else if (v == best) {
        bestMoves.add(m);
      }
      if (best > alpha) alpha = best;
    }
    return bestMoves[rng.nextInt(bestMoves.length)];
  }

  int _negamax(int depth, int alpha, int beta, int ply) {
    if (half >= 100) return 0;
    if (depth <= 0) return _quiesce(alpha, beta, 0);
    final moves = legalMoves();
    if (moves.isEmpty) return inCheck() ? -100000 + ply : 0;
    moves.sort((a, c) => _order(c).compareTo(_order(a)));
    var best = -1 << 30;
    for (final m in moves) {
      final t = copy(history: false).._make(m);
      final v = -t._negamax(depth - 1, -beta, -alpha, ply + 1);
      if (v > best) best = v;
      if (best > alpha) alpha = best;
      if (alpha >= beta) break;
    }
    return best;
  }

  int _quiesce(int alpha, int beta, int qd) {
    final stand = _evaluate();
    if (stand >= beta || qd >= 4) return stand;
    if (stand > alpha) alpha = stand;
    final caps = legalMoves(capturesOnly: true)
      ..sort((a, c) => _order(c).compareTo(_order(a)));
    for (final m in caps) {
      final t = copy(history: false).._make(m);
      final v = -t._quiesce(-beta, -alpha, qd + 1);
      if (v >= beta) return v;
      if (v > alpha) alpha = v;
    }
    return alpha;
  }

  // ---- perft (tests) ----------------------------------------------------------

  int perft(int depth) {
    if (depth == 0) return 1;
    var n = 0;
    for (final m in legalMoves()) {
      final t = copy(history: false).._make(m);
      n += t.perft(depth - 1);
    }
    return n;
  }
}
