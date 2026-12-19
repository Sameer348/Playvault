import 'game_mode.dart';

/// Summary of one finished game, used for stats, achievements and the
/// game-over screen.
class GameResult {
  const GameResult({
    required this.mode,
    required this.difficulty,
    required this.score,
    required this.length,
    required this.maxLength,
    required this.survivalSeconds,
    required this.bestRank,
    required this.foodEaten,
    required this.kills,
    required this.boostSeconds,
    required this.wave,
    required this.died,
    required this.aiCount,
    this.crashes = 0,
    this.killedBy,
    this.hitWall = false,
  });

  final GameMode mode;
  final Difficulty difficulty;
  final int score;
  final int length;
  final int maxLength;
  final double survivalSeconds;
  final int bestRank;
  final int foodEaten;
  final int kills;
  final double boostSeconds;
  final int wave;

  /// False when the game ended by the timer or by the player ending a
  /// practice session.
  final bool died;
  final int aiCount;
  final int crashes;

  /// Rival that ended the last life, if any.
  final String? killedBy;
  final bool hitWall;
}
