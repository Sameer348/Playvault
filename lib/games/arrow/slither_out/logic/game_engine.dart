import 'game_state.dart';
import 'level_model.dart';
import 'snake_model.dart';
import 'collision_detector.dart';
import 'path_validator.dart';

/// What happened when the player tapped a snake.
sealed class MoveResult {
  const MoveResult(this.snake, this.check);

  final SnakeModel snake;
  final PathCheck check;
}

/// The snake had a clear route and has left the board.
class SnakeEscaped extends MoveResult {
  const SnakeEscaped(super.snake, super.check, {required this.levelComplete});

  final bool levelComplete;
}

/// The route was obstructed; the snake stays where it is.
class SnakeBlocked extends MoveResult {
  const SnakeBlocked(super.snake, super.check);
}

/// Pure puzzle logic with no Flutter dependency: taps, undo, restart, hints.
class GameEngine {
  GameEngine(this.level) : state = GameState(level) {
    _board = _buildBoard();
  }

  final LevelModel level;
  GameState state;
  late CollisionDetector _board;

  CollisionDetector _buildBoard() => CollisionDetector(
    width: level.width,
    height: level.height,
    walls: level.walls,
    snakes: state.activeSnakes.values,
  );

  bool get isComplete => state.isComplete;

  SnakeModel? snakeById(int id) => state.activeSnakes[id];

  /// The snake covering [cell], if any.
  SnakeModel? snakeAt(GridPos cell) {
    final id = _board.snakeAt(cell);
    return id == null ? null : state.activeSnakes[id];
  }

  bool isWall(GridPos cell) => _board.isWall(cell);

  PathCheck checkPath(SnakeModel snake) => PathValidator.check(snake, _board);

  bool canEscape(int snakeId) {
    final s = state.activeSnakes[snakeId];
    return s != null && checkPath(s).isClear;
  }

  /// Attempts to move the snake with [snakeId]. Returns null when no such
  /// snake is on the board (already escaped, or a stale id).
  MoveResult? tapSnake(int snakeId) {
    final snake = state.activeSnakes[snakeId];
    if (snake == null) return null;
    final check = checkPath(snake);
    if (!check.isClear) {
      state.mistakes++;
      return SnakeBlocked(snake, check);
    }
    _board.remove(snake);
    state.activeSnakes.remove(snakeId);
    state.escapeOrder.add(snakeId);
    state.moves++;
    return SnakeEscaped(snake, check, levelComplete: state.isComplete);
  }

  bool get canUndo => state.escapeOrder.isNotEmpty;

  /// Puts the most recently escaped snake back. Returns it, or null.
  SnakeModel? undo() {
    if (state.escapeOrder.isEmpty) return null;
    final id = state.escapeOrder.removeLast();
    final snake = level.snakes.firstWhere((s) => s.id == id);
    state.activeSnakes[id] = snake;
    _board.add(snake);
    state.undosUsed++;
    return snake;
  }

  /// Resets the level to its starting layout and clears all counters.
  void restart() {
    state = GameState(level);
    _board = _buildBoard();
  }

  /// A snake that can escape right now, preferring one that unblocks other
  /// snakes so hints feel useful. Null only when the board is empty.
  /// (Because removing snakes only ever frees space, any free snake is a
  /// safe move in a solvable level.)
  SnakeModel? hint({bool countUse = true}) {
    SnakeModel? best;
    var bestScore = -1;
    for (final s in state.activeSnakes.values) {
      if (!checkPath(s).isClear) continue;
      var unblocks = 0;
      for (final other in state.activeSnakes.values) {
        if (other.id != s.id && checkPath(other).blockingSnakeId == s.id) {
          unblocks++;
        }
      }
      if (unblocks > bestScore) {
        bestScore = unblocks;
        best = s;
      }
    }
    if (best != null && countUse) state.hintsUsed++;
    return best;
  }
}
