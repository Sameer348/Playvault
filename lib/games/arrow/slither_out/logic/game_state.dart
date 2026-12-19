import 'level_model.dart';
import 'snake_model.dart';

/// Mutable play state of one level attempt.
///
/// Snakes still on the board live in [activeSnakes]; [escapeOrder] records
/// the ids of snakes that have left, in order, so moves can be undone.
class GameState {
  GameState(this.level)
    : activeSnakes = {for (final s in level.snakes) s.id: s};

  final LevelModel level;
  final Map<int, SnakeModel> activeSnakes;
  final List<int> escapeOrder = [];

  int moves = 0;
  int mistakes = 0;
  int hintsUsed = 0;
  int undosUsed = 0;

  bool get isComplete => activeSnakes.isEmpty;
  int get escapedCount => escapeOrder.length;
  int get totalSnakes => level.snakes.length;

  /// Stars for a finished level: 3 for a clean solve, 2 for up to two
  /// blocked taps, otherwise 1. Hints and undo are free and never cost stars.
  int get stars => mistakes == 0 ? 3 : (mistakes <= 2 ? 2 : 1);
}
