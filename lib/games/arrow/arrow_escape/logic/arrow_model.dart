// Ported from arrow_escape_puzzle (same author). Pure Dart.
/// Core value types for the puzzle: directions, grid positions and arrows.
///
/// This file is pure Dart (no Flutter imports) so the level generator tool
/// and unit tests can use it directly.
library;

/// The four directions an arrow can point (and therefore escape towards).
enum ArrowDirection {
  up(0, -1),
  down(0, 1),
  left(-1, 0),
  right(1, 0);

  const ArrowDirection(this.dx, this.dy);

  /// Column delta for one step in this direction.
  final int dx;

  /// Row delta for one step in this direction (rows grow downwards).
  final int dy;

  bool get isHorizontal => dy == 0;

  ArrowDirection get opposite => switch (this) {
    ArrowDirection.up => ArrowDirection.down,
    ArrowDirection.down => ArrowDirection.up,
    ArrowDirection.left => ArrowDirection.right,
    ArrowDirection.right => ArrowDirection.left,
  };

  static ArrowDirection fromIndex(int index) {
    if (index < 0 || index >= values.length) {
      throw FormatException('Invalid direction index: $index');
    }
    return values[index];
  }
}

/// An immutable (column, row) cell coordinate on the board.
class GridPos {
  const GridPos(this.x, this.y);

  final int x;
  final int y;

  /// Moves [steps] cells in [direction] (negative steps move backwards).
  GridPos step(ArrowDirection direction, [int steps = 1]) =>
      GridPos(x + direction.dx * steps, y + direction.dy * steps);

  @override
  bool operator ==(Object other) =>
      other is GridPos && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => '($x,$y)';
}

/// A straight arrow lying on the grid.
///
/// The arrow occupies [length] cells: its [head] plus `length - 1` cells
/// behind it (opposite to [direction]). It escapes by sliding forward in
/// [direction] until it leaves the board.
class ArrowModel {
  const ArrowModel({
    required this.id,
    required this.head,
    required this.direction,
    required this.length,
  }) : assert(length >= 1);

  /// Unique identifier inside its level.
  final int id;

  /// The cell holding the arrow head.
  final GridPos head;

  /// The exit direction.
  final ArrowDirection direction;

  /// Number of cells the arrow occupies (>= 1).
  final int length;

  /// Occupied cells ordered from head to tail.
  List<GridPos> get cells => [
    for (var i = 0; i < length; i++) head.step(direction, -i),
  ];

  GridPos get tail => head.step(direction, -(length - 1));

  /// Compact JSON form: `[headX, headY, directionIndex, length]`.
  List<int> toJson() => [head.x, head.y, direction.index, length];

  factory ArrowModel.fromJson(int id, List<dynamic> json) {
    if (json.length != 4) {
      throw FormatException('Arrow $id must have 4 values, got $json');
    }
    return ArrowModel(
      id: id,
      head: GridPos(json[0] as int, json[1] as int),
      direction: ArrowDirection.fromIndex(json[2] as int),
      length: json[3] as int,
    );
  }

  @override
  String toString() =>
      'Arrow#$id(${head.x},${head.y} ${direction.name} x$length)';
}
