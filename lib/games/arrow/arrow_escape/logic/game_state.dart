// Ported from arrow_escape_puzzle (same author). Pure Dart.
/// Game state types shared by the engine and the UI. Pure Dart.
library;

/// High-level phase of a running level.
enum GamePhase {
  /// Waiting for input.
  ready,

  /// A tap is being evaluated (transient, inside [PuzzleEngine.tap]).
  selecting,

  /// An arrow is escaping; input is locked until the UI settles the move.
  moving,

  /// An arrow hit a blocker; input is locked until the bounce finishes.
  blocked,

  /// Every arrow escaped.
  completed,

  /// Lives reached zero.
  failed,

  /// The player paused the game.
  paused,
}

/// Outcome of tapping an arrow.
sealed class MoveResult {
  const MoveResult(this.arrowId);
  final int arrowId;
}

/// The arrow had a clear path and was removed.
class MoveEscaped extends MoveResult {
  const MoveEscaped(
    super.arrowId, {
    required this.distance,
    required this.levelCleared,
  });

  /// Cells between the head and the board edge (used for animation).
  final int distance;
  final bool levelCleared;
}

/// The arrow was stopped by another arrow; a life was lost.
class MoveBlocked extends MoveResult {
  const MoveBlocked(
    super.arrowId, {
    required this.blockerId,
    required this.freeSteps,
    required this.livesLeft,
  });

  final int blockerId;

  /// Empty cells in front of the head before the blocker (bump distance).
  final int freeSteps;
  final int livesLeft;
}

/// The tap was ignored (busy, paused, finished, or unknown/removed arrow).
class MoveRejected extends MoveResult {
  const MoveRejected(super.arrowId, this.reason);
  final RejectReason reason;
}

enum RejectReason { busy, notPlaying, unknownArrow, alreadyRemoved }

/// A serialisable snapshot of an in-progress level (used for Continue).
class EngineSnapshot {
  const EngineSnapshot({
    required this.levelId,
    required this.removed,
    required this.lives,
    required this.moves,
    required this.hintsUsed,
    required this.undosUsed,
  });

  final int levelId;
  final List<int> removed;
  final int lives;
  final int moves;
  final int hintsUsed;
  final int undosUsed;

  Map<String, dynamic> toJson() => {
    'level': levelId,
    'removed': removed,
    'lives': lives,
    'moves': moves,
    'hints': hintsUsed,
    'undos': undosUsed,
  };

  static EngineSnapshot? tryParse(Object? json) {
    if (json is! Map) return null;
    try {
      return EngineSnapshot(
        levelId: json['level'] as int,
        removed: [for (final r in json['removed'] as List) r as int],
        lives: json['lives'] as int,
        moves: json['moves'] as int,
        hintsUsed: json['hints'] as int,
        undosUsed: json['undos'] as int,
      );
    } catch (_) {
      return null;
    }
  }
}
