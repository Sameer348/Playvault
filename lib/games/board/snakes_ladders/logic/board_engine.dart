// Ported from hiss_and_climb (same author). Pure Dart.
import 'dart:ui';

/// Zigzag ("boustrophedon") board geometry for a 10 × 10 board.
///
/// Cell 1 is bottom-left, row 1 runs left→right (1..10), row 2 runs
/// right→left (11..20) and so on, so 100 is top-left. Rows/cols returned
/// here are *visual*: row 0 is the top row, col 0 the left column.
class BoardGeometry {
  const BoardGeometry._();

  static const int size = 10;
  static const int cellCount = size * size;

  /// Visual (row, col) of [cell] (1..100).
  static (int row, int col) rowCol(int cell) {
    if (cell < 1 || cell > cellCount) {
      throw RangeError.range(cell, 1, cellCount, 'cell');
    }
    final fromBottom = (cell - 1) ~/ size;
    final along = (cell - 1) % size;
    final col = fromBottom.isEven ? along : size - 1 - along;
    return (size - 1 - fromBottom, col);
  }

  /// Inverse of [rowCol].
  static int cellAt(int row, int col) {
    if (row < 0 || row >= size || col < 0 || col >= size) {
      throw RangeError('row/col out of range: $row,$col');
    }
    final fromBottom = size - 1 - row;
    final along = fromBottom.isEven ? col : size - 1 - col;
    return fromBottom * size + along + 1;
  }

  /// Centre of [cell] in a board drawn with square cells of [cellSize].
  /// Cell 0 (the start pad) sits half a cell below the board, under cell 1.
  static Offset center(int cell, double cellSize, {int padSlot = 0}) {
    if (cell == 0) {
      return Offset(cellSize * (0.5 + padSlot), cellSize * (size + 0.5));
    }
    final (row, col) = rowCol(cell);
    return Offset((col + 0.5) * cellSize, (row + 0.5) * cellSize);
  }

  /// Small offsets (in cell fractions) so up to four tokens sharing a cell
  /// stay visible.
  static Offset shareOffset(int index, int count, double cellSize) {
    if (count <= 1) return Offset.zero;
    const two = [Offset(-0.2, 0), Offset(0.2, 0)];
    const three = [Offset(-0.2, 0.12), Offset(0.2, 0.12), Offset(0, -0.16)];
    const four = [
      Offset(-0.2, -0.14),
      Offset(0.2, -0.14),
      Offset(-0.2, 0.14),
      Offset(0.2, 0.14),
    ];
    final list = count == 2 ? two : (count == 3 ? three : four);
    return list[index % list.length] * cellSize;
  }
}
