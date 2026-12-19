import 'snake_model.dart';

/// What sits on a board cell.
enum CellContent { empty, wall, snake }

/// Constant-time cell lookups for walls and snake bodies.
///
/// Built from the board size, the wall set and the snakes currently on the
/// board. Rebuild (or [remove]/[add]) when snakes leave or return.
class CollisionDetector {
  CollisionDetector({
    required this.width,
    required this.height,
    required Set<GridPos> walls,
    required Iterable<SnakeModel> snakes,
  }) : _walls = List<bool>.filled(width * height, false),
       _owner = List<int>.filled(width * height, -1) {
    for (final w in walls) {
      if (inBounds(w)) _walls[_index(w)] = true;
    }
    for (final s in snakes) {
      add(s);
    }
  }

  final int width;
  final int height;
  final List<bool> _walls;
  final List<int> _owner;

  int _index(GridPos p) => p.y * width + p.x;

  bool inBounds(GridPos p) =>
      p.x >= 0 && p.y >= 0 && p.x < width && p.y < height;

  void add(SnakeModel snake) {
    for (final c in snake.cells) {
      if (inBounds(c)) _owner[_index(c)] = snake.id;
    }
  }

  void remove(SnakeModel snake) {
    for (final c in snake.cells) {
      if (inBounds(c) && _owner[_index(c)] == snake.id) _owner[_index(c)] = -1;
    }
  }

  bool isWall(GridPos p) => inBounds(p) && _walls[_index(p)];

  /// Id of the snake covering [p], or null.
  int? snakeAt(GridPos p) {
    if (!inBounds(p)) return null;
    final id = _owner[_index(p)];
    return id < 0 ? null : id;
  }

  CellContent contentAt(GridPos p) {
    if (isWall(p)) return CellContent.wall;
    if (snakeAt(p) != null) return CellContent.snake;
    return CellContent.empty;
  }

  bool isFree(GridPos p) => contentAt(p) == CellContent.empty;
}
