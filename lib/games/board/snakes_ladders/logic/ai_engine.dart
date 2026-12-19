// Ported from hiss_and_climb (same author). Pure Dart.
import 'dart:math';

import 'game_state.dart';
import 'player.dart';
import 'game_engine.dart';

/// Offline computer opponents.
///
/// AI players roll through the same [GameEngine.roll] as humans, so in
/// Classic Mode every difficulty plays by identical rules (the dice decide
/// everything). Difficulty only matters for the one real choice in Action
/// Mode: whether to spend a lucky star to re-roll.
class AiEngine {
  AiEngine({Random? random}) : _random = random ?? Random();
  final Random _random;

  /// How long the "thinking" indicator shows before the AI rolls.
  Duration thinkTime(AiDifficulty d) => switch (d) {
    AiDifficulty.easy => const Duration(milliseconds: 650),
    AiDifficulty.medium => const Duration(milliseconds: 850),
    AiDifficulty.hard => const Duration(milliseconds: 1050),
  };

  /// Decides whether to re-roll [roll] for the current player.
  bool shouldReroll(GameEngine engine, int roll, AiDifficulty difficulty) {
    final state = engine.state;
    if (state.phase != TurnPhase.awaitingDecision) return false;
    final player = state.currentPlayer;
    final keep = engine.preview(player, roll);
    switch (difficulty) {
      case AiDifficulty.easy:
        // Simple random play.
        return _random.nextInt(4) == 0;
      case AiDifficulty.medium:
        // Avoid an obvious snake bite or a wasted overshoot.
        return keep.hitSnake || keep.events.contains(MoveEvent.overshoot);
      case AiDifficulty.hard:
        // Compare this outcome with the average of a fresh throw.
        final keepScore = score(keep, player);
        var fresh = 0.0;
        for (var v = 1; v <= 6; v++) {
          fresh += score(engine.preview(player, v), player);
        }
        fresh /= 6;
        return fresh > keepScore + 0.75;
    }
  }

  /// Heuristic value of an outcome: final square plus the worth of bonuses.
  static double score(MoveOutcome o, PlayerState p) {
    var s = o.finalPos.toDouble();
    if (o.won) s += 50;
    if (o.extraRoll) s += 3.5;
    if (o.skipNext) s -= 4;
    if (o.gainShield) s += 3;
    if (o.gainStar) s += 2;
    if (o.usedShield) s -= 2;
    return s;
  }
}
