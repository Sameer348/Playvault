/// Core value types for the puzzle: grid positions, directions and snakes.
library;

/// The four directions a snake head can face.
enum Direction {
  up(0, -1),
  down(0, 1),
  left(-1, 0),
  right(1, 0);

  const Direction(this.dx, this.dy);

  final int dx;
  final int dy;

  Direction get opposite => switch (this) {
    Direction.up => Direction.down,
    Direction.down => Direction.up,
    Direction.left => Direction.right,
    Direction.right => Direction.left,
  };

  /// The direction that leads from [from] to the orthogonally adjacent [to],
  /// or null when the two cells are not neighbours.
  static Direction? between(GridPos from, GridPos to) {
    for (final d in Direction.values) {
      if (from.x + d.dx == to.x && from.y + d.dy == to.y) return d;
    }
    return null;
  }

  static Direction parse(String name) => Direction.values.firstWhere(
    (d) => d.name == name,
    orElse: () => throw FormatException('Unknown direction "$name"'),
  );
}

/// An integer cell coordinate on the board. (0,0) is the top-left cell.
class GridPos {
  const GridPos(this.x, this.y);

  final int x;
  final int y;

  GridPos step(Direction d, [int count = 1]) =>
      GridPos(x + d.dx * count, y + d.dy * count);

  bool isAdjacentTo(GridPos other) =>
      (x - other.x).abs() + (y - other.y).abs() == 1;

  List<int> toJson() => [x, y];

  factory GridPos.fromJson(List<dynamic> json) =>
      GridPos((json[0] as num).toInt(), (json[1] as num).toInt());

  @override
  bool operator ==(Object other) =>
      other is GridPos && other.x == x && other.y == y;

  @override
  int get hashCode => x * 7919 + y;

  @override
  String toString() => '($x,$y)';
}

/// A snake on the board.
///
/// [cells] are ordered head first, tail last; consecutive cells are
/// orthogonal neighbours. When tapped, the snake slithers head-first in
/// [direction] and its body follows the head along the same track.
class SnakeModel {
  SnakeModel({
    required this.id,
    required List<GridPos> cells,
    required this.direction,
    required this.colorIndex,
  }) : cells = List.unmodifiable(cells);

  final int id;
  final List<GridPos> cells;
  final Direction direction;
  final int colorIndex;

  GridPos get head => cells.first;
  GridPos get tail => cells.last;
  int get length => cells.length;

  Map<String, dynamic> toJson() => {
    'cells': [for (final c in cells) c.toJson()],
    'dir': direction.name,
    'color': colorIndex,
  };

  factory SnakeModel.fromJson(int id, Map<String, dynamic> json) {
    final cells = [
      for (final c in json['cells'] as List<dynamic>)
        GridPos.fromJson(c as List<dynamic>),
    ];
    return SnakeModel(
      id: id,
      cells: cells,
      direction: Direction.parse(json['dir'] as String),
      colorIndex: (json['color'] as num?)?.toInt() ?? id,
    );
  }

  @override
  String toString() => 'Snake#$id(${direction.name}, $cells)';
}
