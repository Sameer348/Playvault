import 'dart:typed_data';

/// Uniform-grid spatial hash rebuilt each frame with a counting sort.
///
/// Building is O(n) and allocation-free once the buffers have grown, and a
/// radius query only scans the few cells it overlaps, so collision and AI
/// sensing never compare every object with every other object.
class SpatialGrid {
  SpatialGrid({required this.extent, required this.cellSize})
    : cols = (2 * extent / cellSize).ceil() {
    final cells = cols * cols;
    cellStart = Int32List(cells + 1);
    _cursor = Int32List(cells);
  }

  /// The grid covers [-extent, extent] on both axes; points outside are
  /// clamped into the border cells.
  final double extent;
  final double cellSize;
  final int cols;

  late final Int32List cellStart;
  late final Int32List _cursor;
  Int32List items = Int32List(256);
  Int32List _cellOf = Int32List(256);
  int count = 0;

  int _cellCoord(double v) {
    final c = ((v + extent) / cellSize).floor();
    return c < 0 ? 0 : (c >= cols ? cols - 1 : c);
  }

  int cellIndex(double x, double y) => _cellCoord(y) * cols + _cellCoord(x);

  void build(Float64List xs, Float64List ys, int n) {
    if (items.length < n) {
      final cap = n * 2;
      items = Int32List(cap);
      _cellOf = Int32List(cap);
    }
    count = n;
    final cells = cols * cols;
    _cursor.fillRange(0, cells, 0);
    for (var i = 0; i < n; i++) {
      final c = cellIndex(xs[i], ys[i]);
      _cellOf[i] = c;
      _cursor[c]++;
    }
    var acc = 0;
    for (var c = 0; c < cells; c++) {
      cellStart[c] = acc;
      acc += _cursor[c];
      _cursor[c] = cellStart[c];
    }
    cellStart[cells] = acc;
    for (var i = 0; i < n; i++) {
      items[_cursor[_cellOf[i]]++] = i;
    }
  }

  /// Writes the indices of items in cells overlapping the circle into
  /// [out] (grown if needed) and returns how many were written. Callers
  /// still do the exact distance test.
  int query(double x, double y, double r, QueryBuffer out) {
    final x0 = _cellCoord(x - r), x1 = _cellCoord(x + r);
    final y0 = _cellCoord(y - r), y1 = _cellCoord(y + r);
    var n = 0;
    for (var cy = y0; cy <= y1; cy++) {
      final row = cy * cols;
      for (var cx = x0; cx <= x1; cx++) {
        final c = row + cx;
        final end = cellStart[c + 1];
        for (var k = cellStart[c]; k < end; k++) {
          out.ensure(n + 1);
          out.data[n++] = items[k];
        }
      }
    }
    return n;
  }
}

/// Reusable result buffer for [SpatialGrid.query].
class QueryBuffer {
  Int32List data = Int32List(256);

  void ensure(int n) {
    if (n <= data.length) return;
    final next = Int32List(data.length * 2 > n ? data.length * 2 : n * 2);
    next.setRange(0, data.length, data);
    data = next;
  }
}
