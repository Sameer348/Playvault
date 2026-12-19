import 'dart:math' as math;
import 'dart:ui';

import '../game/models/bottle.dart';
import 'bottle_geometry.dart';

/// Responsive placement of bottles inside the board area. Uses only
/// proportions of the available size – no fixed pixel positions – so it
/// adapts to every iPhone/iPad size and aspect ratio.
class BoardLayout {
  BoardLayout._(this.size, this.rects, this.baseWidth);

  final Size size;

  /// Resting rect (unrotated bottle box) for each bottle.
  final List<Rect> rects;
  final double baseWidth;

  static int rowsFor(int n, Size size) {
    final wide = size.width > size.height * 0.9;
    if (n <= (wide ? 8 : 5)) return 1;
    if (n <= (wide ? 16 : 12)) return 2;
    return 3;
  }

  factory BoardLayout.compute(Size size, List<Bottle> bottles) {
    final n = bottles.length;
    if (n == 0 || size.isEmpty) return BoardLayout._(size, const [], 0);
    final rows = rowsFor(n, size);
    final perRow = (n / rows).ceil();
    final aspect = bottles
        .map((b) => BottleGeometry.aspect(b.shape))
        .reduce(math.max);

    // Width limited by columns; height limited by rows (+ headroom so a
    // pouring bottle can rise above the top row).
    final colW = size.width / perRow;
    final byWidth = colW * 0.62;
    final rowH = size.height / (rows + 0.45);
    final byHeight = rowH / (aspect * 1.18);
    final w = math.min(byWidth, byHeight).clamp(18.0, 110.0);
    final h = w * aspect;

    final rects = <Rect>[];
    final usedH = rows * h * 1.18;
    final top0 = (size.height - usedH) / 2 + size.height * 0.08;
    var index = 0;
    for (var r = 0; r < rows; r++) {
      final remaining = n - index;
      final count = math.min(perRow, (remaining / (rows - r)).ceil());
      final gap = size.width / count;
      final baseline = top0 + h * 1.18 * r + h;
      for (var c = 0; c < count; c++) {
        final b = bottles[index];
        final s = BottleGeometry.scale(b.shape);
        final bw = w * s;
        final bh = w * BottleGeometry.aspect(b.shape) * s;
        final cx = gap * (c + 0.5);
        rects.add(Rect.fromLTWH(cx - bw / 2, baseline - bh, bw, bh));
        index++;
      }
    }
    return BoardLayout._(size, rects, w);
  }

  /// Index of the bottle under [p] (generous touch targets), or null.
  int? hitTest(Offset p) {
    int? best;
    var bestD = double.infinity;
    for (var i = 0; i < rects.length; i++) {
      final r = rects[i];
      final hit = Rect.fromLTRB(
        r.left - r.width * 0.35,
        r.top - r.height * 0.25,
        r.right + r.width * 0.35,
        r.bottom + r.height * 0.1,
      );
      if (!hit.contains(p)) continue;
      final d = (r.center - p).distanceSquared;
      if (d < bestD) {
        bestD = d;
        best = i;
      }
    }
    return best;
  }
}
