import 'level_model.dart';
import 'snake_model.dart';
import 'collision_detector.dart';
import 'path_validator.dart';

/// Outcome of validating a level.
class ValidationResult {
  const ValidationResult({
    required this.errors,
    required this.solution,
    required this.depth,
    required this.stuckSnakes,
  });

  /// Structural problems (overlaps, broken bodies, out-of-bounds…).
  final List<String> errors;

  /// One valid escape order (snake ids). Complete only when solvable.
  final List<int> solution;

  /// Number of "rounds" needed when every free snake leaves at once. A
  /// rough measure of how deep the dependency chains in the puzzle run.
  final int depth;

  /// Snakes that can never leave (empty for a solvable level).
  final List<int> stuckSnakes;

  bool get isSolvable => errors.isEmpty && stuckSnakes.isEmpty;
}

/// Checks that a level is well formed and can be fully cleared.
///
/// Solvability is decided exactly: removing a snake only ever frees cells,
/// so a snake that can move now can still move after any other move. That
/// makes the puzzle monotone, and repeatedly removing every free snake
/// clears the board if and only if some escape order exists. It also means
/// a solvable level can never reach a dead end, whatever order the player
/// chooses.
class LevelValidator {
  const LevelValidator._();

  static List<String> structuralErrors(LevelModel level) {
    final errors = <String>[];
    if (level.width < 2 || level.height < 2) {
      errors.add('Board must be at least 2x2');
    }
    if (level.snakes.isEmpty) errors.add('Level has no snakes');
    final seen = <GridPos, String>{};
    for (final w in level.walls) {
      if (!level.inBounds(w)) errors.add('Wall $w is outside the board');
      seen[w] = 'wall';
    }
    for (final s in level.snakes) {
      if (s.length < 2) errors.add('Snake ${s.id} is shorter than 2 cells');
      for (var i = 0; i < s.cells.length; i++) {
        final c = s.cells[i];
        if (!level.inBounds(c)) errors.add('Snake ${s.id} cell $c is outside');
        final prior = seen[c];
        if (prior != null) {
          errors.add('Snake ${s.id} overlaps $prior at $c');
        }
        seen[c] = 'snake ${s.id}';
        if (i > 0 && !c.isAdjacentTo(s.cells[i - 1])) {
          errors.add('Snake ${s.id} body is broken at $c');
        }
      }
      if (s.length >= 2 && s.head.step(s.direction) == s.cells[1]) {
        errors.add('Snake ${s.id} faces into its own neck');
      }
    }
    return errors;
  }

  static ValidationResult validate(LevelModel level) {
    final errors = structuralErrors(level);
    if (errors.isNotEmpty) {
      return ValidationResult(
        errors: errors,
        solution: const [],
        depth: 0,
        stuckSnakes: const [],
      );
    }
    final remaining = {for (final s in level.snakes) s.id: s};
    final board = CollisionDetector(
      width: level.width,
      height: level.height,
      walls: level.walls,
      snakes: level.snakes,
    );
    final solution = <int>[];
    var depth = 0;
    while (remaining.isNotEmpty) {
      final free = [
        for (final s in remaining.values)
          if (PathValidator.check(s, board).isClear) s,
      ];
      if (free.isEmpty) break;
      depth++;
      for (final s in free) {
        board.remove(s);
        remaining.remove(s.id);
        solution.add(s.id);
      }
    }
    return ValidationResult(
      errors: const [],
      solution: solution,
      depth: depth,
      stuckSnakes: remaining.keys.toList()..sort(),
    );
  }

  static bool isSolvable(LevelModel level) => validate(level).isSolvable;
}
