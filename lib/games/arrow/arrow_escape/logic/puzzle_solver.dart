// Ported from arrow_escape_puzzle (same author). Pure Dart.
/// Solver used for hints, validation and difficulty metrics. Pure Dart.
///
/// ## Why a greedy solver is exact
///
/// Removing an arrow only ever *empties* cells; it never adds an obstacle.
/// So if arrow A can escape now, it can still escape after any other arrow
/// is removed. The set of free arrows only grows, which means the order in
/// which free arrows are removed never matters: if *some* solution exists,
/// repeatedly removing *any* free arrow will find one. Conversely, if at
/// some point no arrow is free, no future move can ever free one, so the
/// position is a dead end. This gives an O(n²·side) exact solver.
library;

import 'arrow_model.dart';
import 'collision_detector.dart';

class PuzzleSolver {
  const PuzzleSolver._();

  static CollisionDetector _detectorFor(
    int width,
    int height,
    Iterable<ArrowModel> arrows,
  ) {
    final d = CollisionDetector(width, height);
    for (final a in arrows) {
      d.place(a);
    }
    return d;
  }

  /// Ids of arrows (from [active]) whose exit path is currently clear.
  static List<int> freeArrows(int width, int height, List<ArrowModel> active) {
    final d = _detectorFor(width, height, active);
    return [
      for (final a in active)
        if (d.scan(a).isClear) a.id,
    ];
  }

  /// Returns a full removal order for [active], or null if it is unsolvable.
  static List<int>? solve(int width, int height, List<ArrowModel> active) {
    final d = _detectorFor(width, height, active);
    final remaining = List<ArrowModel>.of(active);
    final order = <int>[];
    while (remaining.isNotEmpty) {
      final index = remaining.indexWhere((a) => d.scan(a).isClear);
      if (index < 0) return null;
      final a = remaining.removeAt(index);
      d.remove(a);
      order.add(a.id);
    }
    return order;
  }

  /// Number of "waves" needed if every free arrow were removed at once.
  /// A rough measure of dependency-chain depth (1 = all free at start).
  static int depth(int width, int height, List<ArrowModel> active) {
    final d = _detectorFor(width, height, active);
    var remaining = List<ArrowModel>.of(active);
    var waves = 0;
    while (remaining.isNotEmpty) {
      final free = remaining.where((a) => d.scan(a).isClear).toList();
      if (free.isEmpty) return -1;
      for (final a in free) {
        d.remove(a);
      }
      remaining = remaining.where((a) => !free.contains(a)).toList();
      waves++;
    }
    return waves;
  }

  /// Picks the most helpful free arrow: the one standing in the exit path of
  /// the most other arrows (ties broken by lowest id). Null if none is free.
  static int? bestHint(int width, int height, List<ArrowModel> active) {
    if (active.isEmpty) return null;
    final d = _detectorFor(width, height, active);
    int? best;
    var bestScore = -1;
    for (final a in active) {
      if (!d.scan(a).isClear) continue;
      var score = 0;
      final cells = a.cells.toSet();
      for (final other in active) {
        if (other.id == a.id) continue;
        if (d.exitPath(other).any(cells.contains)) score++;
      }
      if (score > bestScore || (score == bestScore && a.id < best!)) {
        best = a.id;
        bestScore = score;
      }
    }
    return best;
  }
}
