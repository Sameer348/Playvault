// Ported from hiss_and_climb (same author). Pure Dart.
import 'game_settings.dart';
import 'player.dart';

enum TurnPhase {
  /// The current player must roll.
  awaitingRoll,

  /// Action Mode: the current player rolled and may spend a lucky star.
  awaitingDecision,

  /// Somebody reached 100.
  finished,
}

/// The full, serialisable state of a game. Only [GameEngine] mutates it.
class GameState {
  GameState({required this.players, required this.rules})
    : assert(players.length >= 2 && players.length <= 4);

  final List<PlayerState> players;
  final GameRules rules;

  int current = 0;
  TurnPhase phase = TurnPhase.awaitingRoll;
  int? pendingRoll;
  int? lastRoll;
  int turn = 1;
  int? winner;

  PlayerState get currentPlayer => players[current];
  bool get isOver => phase == TurnPhase.finished;

  /// Indexes ordered winner first, then by board position (then seat order).
  List<int> rankings() {
    final idx = List<int>.generate(players.length, (i) => i);
    idx.sort((a, b) {
      if (a == winner) return -1;
      if (b == winner) return 1;
      final byPos = players[b].position.compareTo(players[a].position);
      return byPos != 0 ? byPos : a.compareTo(b);
    });
    return idx;
  }

  /// Leader's progress 0..1, for the progress bar.
  double get leaderProgress =>
      players.map((p) => p.position).reduce((a, b) => a > b ? a : b) / 100.0;

  Map<String, Object?> toJson() => {
    'v': 1,
    'players': players.map((p) => p.toJson()).toList(),
    'rules': rules.toJson(),
    'current': current,
    'phase': phase.name,
    'pending': pendingRoll,
    'last': lastRoll,
    'turn': turn,
    'winner': winner,
  };

  factory GameState.fromJson(Map<String, Object?> j) {
    final s = GameState(
      players: (j['players'] as List)
          .map((e) => PlayerState.fromJson((e as Map).cast<String, Object?>()))
          .toList(),
      rules: GameRules.fromJson((j['rules'] as Map).cast<String, Object?>()),
    );
    s.current = j['current'] as int;
    s.phase = TurnPhase.values.byName(j['phase'] as String);
    s.pendingRoll = j['pending'] as int?;
    s.lastRoll = j['last'] as int?;
    s.turn = j['turn'] as int;
    s.winner = j['winner'] as int?;
    return s;
  }
}
