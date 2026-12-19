/// Ludo rules. Pure Dart, no Flutter: fully unit-testable.
///
/// ## Coordinates
/// Each token has a *progress* value relative to its own colour:
/// * `-1`       in the yard
/// * `0..50`    on the shared 52-square main track (0 = own start square)
/// * `51..55`   in the colour's private home column
/// * `56`       home (finished)
///
/// The absolute main-track square is `(progress + startOffset) % 52`.
///
/// ## Rules implemented
/// * A 6 is needed to bring a token out of the yard onto its start square.
/// * Rolling a 6 gives another roll; a third 6 in a row forfeits the turn.
/// * Landing on an opponent on a non-safe square sends it back to its yard
///   and earns another roll. Start squares and star squares are safe.
/// * Reaching home needs an exact roll and earns another roll.
/// * Classic: the first player with all four tokens home wins.
///   Quick: the first player to bring one token home wins.
library;

import 'dart:math';

enum LudoColor { red, green, yellow, blue }

enum LudoVariant { classic, quick }

enum LudoPhase { awaitingRoll, awaitingMove, finished }

const int kTrackLength = 52;
const int kLastTrackStep = 50;
const int kHome = 56;
const int kTokensPerPlayer = 4;

/// Absolute squares where tokens cannot be captured.
const Set<int> kSafeSquares = {0, 8, 13, 21, 26, 34, 39, 47};

int startOffset(LudoColor c) => c.index * 13;

/// Absolute track square for [progress] of [color], or null when the token
/// is not on the shared track (yard, home column, home).
int? absoluteSquare(LudoColor color, int progress) {
  if (progress < 0 || progress > kLastTrackStep) return null;
  return (progress + startOffset(color)) % kTrackLength;
}

/// Which colours sit at the table for [players] seats.
List<LudoColor> colorsFor(int players) => switch (players) {
  2 => const [LudoColor.red, LudoColor.yellow],
  3 => const [LudoColor.red, LudoColor.green, LudoColor.yellow],
  _ => LudoColor.values,
};

class LudoPlayer {
  LudoPlayer({
    required this.color,
    required this.isAi,
    required this.name,
    List<int>? tokens,
  }) : tokens = tokens ?? List.filled(kTokensPerPlayer, -1);

  final LudoColor color;
  final bool isAi;
  final String name;
  final List<int> tokens;

  int get homeCount => tokens.where((t) => t == kHome).length;
  int get totalProgress => tokens.fold(0, (a, t) => a + (t < 0 ? 0 : t));

  Map<String, Object?> toJson() => {
    'c': color.name,
    'ai': isAi,
    'n': name,
    't': tokens,
  };

  factory LudoPlayer.fromJson(Map<String, Object?> j) => LudoPlayer(
    color: LudoColor.values.byName(j['c']! as String),
    isAi: j['ai']! as bool,
    name: j['n']! as String,
    tokens: [for (final t in j['t']! as List) t as int],
  );
}

/// One token being captured during a move.
class Capture {
  const Capture(this.player, this.token, this.fromProgress);
  final int player;
  final int token;
  final int fromProgress;
}

class LudoMove {
  const LudoMove({
    required this.player,
    required this.token,
    required this.from,
    required this.to,
    required this.captures,
    required this.extraTurn,
    required this.won,
  });

  final int player;
  final int token;
  final int from;
  final int to;
  final List<Capture> captures;
  final bool extraTurn;
  final bool won;

  /// Every progress value the token passes through, excluding [from].
  List<int> get path =>
      from < 0 ? [0] : [for (var p = from + 1; p <= to; p++) p];
}

/// Result of a roll.
class LudoRoll {
  const LudoRoll({
    required this.player,
    required this.value,
    required this.movable,
    this.forfeited = false,
  });
  final int player;
  final int value;

  /// Token indices the player may move. Empty → the turn passed on.
  final List<int> movable;

  /// Third six in a row: the turn is lost.
  final bool forfeited;

  bool get passed => movable.isEmpty;
}

class LudoEngine {
  LudoEngine({
    required this.players,
    this.variant = LudoVariant.classic,
    Random? random,
  }) : _rng = random ?? Random.secure();

  final List<LudoPlayer> players;
  final LudoVariant variant;
  final Random _rng;

  int current = 0;
  LudoPhase phase = LudoPhase.awaitingRoll;
  int? dice;
  int sixesInRow = 0;
  int turn = 1;
  int? winner;
  List<int> movable = const [];

  LudoPlayer get currentPlayer => players[current];
  bool get isOver => phase == LudoPhase.finished;

  /// Where token [t] of player [p] would end up with [value], or null if it
  /// cannot move.
  int? target(int p, int t, int value) {
    final pos = players[p].tokens[t];
    if (pos == kHome) return null;
    if (pos < 0) return value == 6 ? 0 : null;
    final to = pos + value;
    return to > kHome ? null : to;
  }

  List<int> movableTokens(int p, int value) => [
    for (var t = 0; t < kTokensPerPlayer; t++)
      if (target(p, t, value) != null) t,
  ];

  /// Rolls the die for the current player ([forced] for tests / replays).
  LudoRoll roll([int? forced]) {
    if (phase != LudoPhase.awaitingRoll) {
      throw StateError('roll() during $phase');
    }
    final value = forced ?? _rng.nextInt(6) + 1;
    if (value < 1 || value > 6) throw ArgumentError.value(value, 'dice');
    dice = value;
    final p = current;
    sixesInRow = value == 6 ? sixesInRow + 1 : 0;
    if (sixesInRow == 3) {
      _passTurn();
      return LudoRoll(
        player: p,
        value: value,
        movable: const [],
        forfeited: true,
      );
    }
    final options = movableTokens(p, value);
    if (options.isEmpty) {
      // No legal move. A 6 still earns the next roll.
      if (value != 6) _passTurn();
      return LudoRoll(player: p, value: value, movable: const []);
    }
    movable = options;
    phase = LudoPhase.awaitingMove;
    return LudoRoll(player: p, value: value, movable: options);
  }

  /// Moves token [t] of the current player by the rolled value.
  LudoMove move(int t) {
    if (phase != LudoPhase.awaitingMove || !movable.contains(t)) {
      throw StateError('illegal move of token $t during $phase');
    }
    final p = current;
    final value = dice!;
    final from = players[p].tokens[t];
    final to = target(p, t, value)!;
    players[p].tokens[t] = to;

    final captures = <Capture>[];
    final abs = absoluteSquare(players[p].color, to);
    if (abs != null && !kSafeSquares.contains(abs)) {
      for (var q = 0; q < players.length; q++) {
        if (q == p) continue;
        for (var k = 0; k < kTokensPerPlayer; k++) {
          final other = players[q].tokens[k];
          if (absoluteSquare(players[q].color, other) == abs) {
            captures.add(Capture(q, k, other));
            players[q].tokens[k] = -1;
          }
        }
      }
    }

    final won = variant == LudoVariant.quick
        ? to == kHome
        : players[p].homeCount == kTokensPerPlayer;
    movable = const [];
    if (won) {
      winner = p;
      phase = LudoPhase.finished;
      return LudoMove(
        player: p,
        token: t,
        from: from,
        to: to,
        captures: captures,
        extraTurn: false,
        won: true,
      );
    }
    final extra = value == 6 || captures.isNotEmpty || to == kHome;
    if (extra) {
      phase = LudoPhase.awaitingRoll;
      if (value != 6) sixesInRow = 0;
    } else {
      _passTurn();
    }
    return LudoMove(
      player: p,
      token: t,
      from: from,
      to: to,
      captures: captures,
      extraTurn: extra,
      won: false,
    );
  }

  void _passTurn() {
    sixesInRow = 0;
    movable = const [];
    current = (current + 1) % players.length;
    phase = LudoPhase.awaitingRoll;
    turn++;
  }

  // ---------------------------------------------------------------- save

  Map<String, Object?> toJson() => {
    'v': 1,
    'players': [for (final p in players) p.toJson()],
    'variant': variant.name,
    'current': current,
    'phase': phase.name,
    'dice': dice,
    'sixes': sixesInRow,
    'turn': turn,
    'winner': winner,
    'movable': movable,
  };

  static LudoEngine? fromJson(Map<String, Object?> j, {Random? random}) {
    try {
      if (j['v'] != 1) return null;
      final e = LudoEngine(
        players: [
          for (final p in j['players']! as List)
            LudoPlayer.fromJson((p as Map).cast<String, Object?>()),
        ],
        variant: LudoVariant.values.byName(j['variant']! as String),
        random: random,
      );
      e.current = j['current']! as int;
      e.phase = LudoPhase.values.byName(j['phase']! as String);
      e.dice = j['dice'] as int?;
      e.sixesInRow = j['sixes']! as int;
      e.turn = j['turn']! as int;
      e.winner = j['winner'] as int?;
      e.movable = [for (final m in j['movable']! as List) m as int];
      for (final p in e.players) {
        if (p.tokens.length != kTokensPerPlayer ||
            p.tokens.any((t) => t < -1 || t > kHome)) {
          return null;
        }
      }
      return e;
    } catch (_) {
      return null;
    }
  }
}

/// Computer opponent. Easy picks at random; medium follows simple
/// priorities; hard scores each option including the risk of capture.
class LudoAi {
  LudoAi({Random? random}) : _rng = random ?? Random();
  final Random _rng;

  int choose(LudoEngine e, int level) {
    final options = e.movable;
    if (options.length == 1 || level <= 0) {
      return options[_rng.nextInt(options.length)];
    }
    var best = options.first;
    var bestScore = double.negativeInfinity;
    for (final t in options) {
      final s = level == 1 ? _simple(e, t) : _score(e, t);
      if (s > bestScore) {
        bestScore = s;
        best = t;
      }
    }
    return best;
  }

  bool _captures(LudoEngine e, int t, int to) {
    final p = e.current;
    final abs = absoluteSquare(e.players[p].color, to);
    if (abs == null || kSafeSquares.contains(abs)) return false;
    for (var q = 0; q < e.players.length; q++) {
      if (q == p) continue;
      for (final o in e.players[q].tokens) {
        if (absoluteSquare(e.players[q].color, o) == abs) return true;
      }
    }
    return false;
  }

  double _simple(LudoEngine e, int t) {
    final from = e.currentPlayer.tokens[t];
    final to = e.target(e.current, t, e.dice!)!;
    if (_captures(e, t, to)) return 100;
    if (to == kHome) return 90;
    if (from < 0) return 80;
    return to.toDouble();
  }

  /// Opponent tokens that could reach absolute square [abs] next turn.
  int _threats(LudoEngine e, int abs) {
    var n = 0;
    for (var q = 0; q < e.players.length; q++) {
      if (q == e.current) continue;
      final pl = e.players[q];
      for (final o in pl.tokens) {
        final oAbs = absoluteSquare(pl.color, o);
        if (oAbs == null) continue;
        final d = (abs - oAbs) % kTrackLength;
        if (d >= 1 && d <= 6 && o + d <= kLastTrackStep) n++;
      }
    }
    return n;
  }

  double _score(LudoEngine e, int t) {
    final color = e.currentPlayer.color;
    final from = e.currentPlayer.tokens[t];
    final to = e.target(e.current, t, e.dice!)!;
    var s = 0.0;
    if (_captures(e, t, to)) s += 60;
    if (to == kHome) s += 50;
    if (from < 0) s += 35;
    if (from <= kLastTrackStep && to > kLastTrackStep) {
      s += 25; // safe in home column
    }
    s += to * 0.4;
    final absTo = absoluteSquare(color, to);
    final absFrom = absoluteSquare(color, from);
    if (absTo != null && !kSafeSquares.contains(absTo)) {
      s -= _threats(e, absTo) * 18;
    }
    if (absTo != null && kSafeSquares.contains(absTo)) s += 8;
    if (absFrom != null && !kSafeSquares.contains(absFrom)) {
      s += _threats(e, absFrom) * 12; // escaping danger
    }
    return s + _rng.nextDouble();
  }
}
