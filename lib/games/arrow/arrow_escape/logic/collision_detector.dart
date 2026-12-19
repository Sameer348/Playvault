// Ported from arrow_escape_puzzle (same author). Pure Dart.
/// Grid occupancy and path collision checks. Pure Dart.
library;

import 'arrow_model.dart';

/// Result of scanning an arrow's exit path.
class PathScan {
  const PathScan({
    required this.blockerId,
    required this.freeSteps,
    required this.pathLength,
  });

  /// Id of the first arrow in the path, or null when the path is clear.
  final int? blockerId;

  /// Empty cells in front of the head before the blocker (or the edge).
  final int freeSteps;

  /// Total cells between the head and the board edge.
  final int pathLength;

  bool get isClear => blockerId == null;
}

/// Tracks which arrow occupies each cell of a `width x height` board.
///
/// Cells hold an arrow id or [empty]. Only *active* arrows are stored, so
/// removed arrows are ignored automatically.
class CollisionDetector {
  CollisionDetector(this.width, this.height)
    : _cells = List<int>.filled(width * height, empty);

  static const int empty = -1;

  final int width;
  final int height;
  final List<int> _cells;

  bool inBounds(GridPos p) =>
      p.x >= 0 && p.y >= 0 && p.x < width && p.y < height;

  int _index(GridPos p) => p.y * width + p.x;

  /// Arrow id at [p], or null if empty / out of bounds.
  int? occupantAt(GridPos p) {
    if (!inBounds(p)) return null;
    final id = _cells[_index(p)];
    return id == empty ? null : id;
  }

  /// Whether [arrow] fits: every cell in bounds and not owned by another arrow.
  bool canPlace(ArrowModel arrow) {
    for (final c in arrow.cells) {
      if (!inBounds(c)) return false;
      final owner = _cells[_index(c)];
      if (owner != empty && owner != arrow.id) return false;
    }
    return true;
  }

  /// Marks [arrow]'s cells as occupied. Throws if it does not fit.
  void place(ArrowModel arrow) {
    if (!canPlace(arrow)) {
      throw StateError('Cannot place $arrow: out of bounds or overlapping');
    }
    for (final c in arrow.cells) {
      _cells[_index(c)] = arrow.id;
    }
  }

  /// Clears [arrow]'s cells (only those it owns).
  void remove(ArrowModel arrow) {
    for (final c in arrow.cells) {
      if (inBounds(c) && _cells[_index(c)] == arrow.id) {
        _cells[_index(c)] = empty;
      }
    }
  }

  void clear() => _cells.fillRange(0, _cells.length, empty);

  /// Every cell from just in front of the head up to the board edge.
  List<GridPos> exitPath(ArrowModel arrow) {
    final path = <GridPos>[];
    var p = arrow.head.step(arrow.direction);
    while (inBounds(p)) {
      path.add(p);
      p = p.step(arrow.direction);
    }
    return path;
  }

  /// Scans [arrow]'s exit path for the first other active arrow.
  PathScan scan(ArrowModel arrow) {
    final path = exitPath(arrow);
    for (var i = 0; i < path.length; i++) {
      final owner = _cells[_index(path[i])];
      if (owner != empty && owner != arrow.id) {
        return PathScan(
          blockerId: owner,
          freeSteps: i,
          pathLength: path.length,
        );
      }
    }
    return PathScan(
      blockerId: null,
      freeSteps: path.length,
      pathLength: path.length,
    );
  }
}
