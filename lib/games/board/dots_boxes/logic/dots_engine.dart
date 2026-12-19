/// Dots and Boxes on a grid of w × h boxes. Pure Dart.
///
/// Lines are numbered horizontals first: horizontal (r, c) is r * w + c for
/// r in 0..h, c in 0..w-1; then verticals (r, c) for r in 0..h-1 and
/// c in 0..w. Completing a box scores it and earns another turn.
library;

import 'dart:math';

class DotsBoxes {
  DotsBoxes(this.w, this.h)
    : lines = List.filled((h + 1) * w + h * (w + 1), -1),
      boxes = List.filled(w * h, -1);

  DotsBoxes._(this.w, this.h, this.lines, this.boxes, this.turn, this.last);

  final int w;
  final int h;

  /// Who drew each line (-1 = not drawn).
  final List<int> lines;

  /// Who owns each box (-1 = open).
  final List<int> boxes;
  int turn = 0;
  int? last;

  DotsBoxes copy() =>
      DotsBoxes._(w, h, List.of(lines), List.of(boxes), turn, last);

  int get hCount => (h + 1) * w;
  bool isHorizontal(int line) => line < hCount;

  /// Row and column of a line within its own family.
  (int, int) rc(int line) => isHorizontal(line)
      ? (line ~/ w, line % w)
      : ((line - hCount) ~/ (w + 1), (line - hCount) % (w + 1));

  int hLine(int r, int c) => r * w + c;
  int vLine(int r, int c) => hCount + r * (w + 1) + c;

  /// The four lines around box (r, c): top, bottom, left, right.
  List<int> sides(int box) {
    final r = box ~/ w, c = box % w;
    return [hLine(r, c), hLine(r + 1, c), vLine(r, c), vLine(r, c + 1)];
  }

  /// Boxes that a line borders (one or two).
  List<int> boxesOf(int line) {
    final (r, c) = rc(line);
    if (isHorizontal(line)) {
      return [if (r > 0) (r - 1) * w + c, if (r < h) r * w + c];
    }
    return [if (c > 0) r * w + c - 1, if (c < w) r * w + c];
  }

  int drawnAround(int box) => sides(box).where((l) => lines[l] >= 0).length;

  List<int> get free => [
    for (var i = 0; i < lines.length; i++)
      if (lines[i] < 0) i,
  ];

  bool get isOver => boxes.every((b) => b >= 0);
  int score(int side) => boxes.where((b) => b == side).length;

  int? get winner {
    if (!isOver) return null;
    final a = score(0), b = score(1);
    return a == b ? null : (a > b ? 0 : 1);
  }

  /// Draws a line for the side to move. Returns the boxes it completed, or
  /// null when the line was already drawn.
  List<int>? play(int line) {
    if (line < 0 || line >= lines.length || lines[line] >= 0 || isOver) {
      return null;
    }
    lines[line] = turn;
    last = line;
    final done = [
      for (final b in boxesOf(line))
        if (drawnAround(b) == 4) b,
    ];
    for (final b in done) {
      boxes[b] = turn;
    }
    if (done.isEmpty) turn = 1 - turn;
    return done;
  }

  // ---- computer -----------------------------------------------------------

  bool _completes(int line) => boxesOf(line).any((b) => drawnAround(b) == 3);

  /// Drawing it gives the opponent a box (a third side somewhere).
  bool _gives(int line) => boxesOf(line).any((b) => drawnAround(b) == 2);

  /// Boxes the side to move could take in a row after [line] is drawn by
  /// the other side.
  int _giveaway(int line) {
    final t = copy();
    t.lines[line] = 1 - t.turn;
    var taken = 0;
    while (true) {
      final grab = t.free.where(t._completes).firstOrNull;
      if (grab == null) break;
      for (final b in t.boxesOf(grab)) {
        if (t.drawnAround(b) == 3) taken++;
      }
      t.lines[grab] = t.turn;
    }
    return taken;
  }

  /// [level] 0 easy, 1 medium, 2 hard.
  int chooseLine({int level = 2, Random? rng}) {
    rng ??= Random();
    final free = this.free;
    if (level == 0 && rng.nextDouble() < 0.4) {
      return free[rng.nextInt(free.length)];
    }
    final takes = free.where(_completes).toList();
    if (takes.isNotEmpty) return takes[rng.nextInt(takes.length)];
    final safe = free.where((l) => !_gives(l)).toList();
    if (safe.isNotEmpty) return safe[rng.nextInt(safe.length)];
    if (level < 2) return free[rng.nextInt(free.length)];
    // Only bad moves left: give away the smallest chain.
    var best = 1 << 30;
    final options = <int>[];
    for (final l in free) {
      final g = _giveaway(l);
      if (g < best) {
        best = g;
        options
          ..clear()
          ..add(l);
      } else if (g == best) {
        options.add(l);
      }
    }
    return options[rng.nextInt(options.length)];
  }

  Map<String, Object?> toJson() => {
    'w': w,
    'h': h,
    'l': List.of(lines),
    'b': List.of(boxes),
    't': turn,
    'last': last,
  };

  static DotsBoxes? fromJson(Map<String, Object?> j) {
    try {
      final w = j['w']! as int, h = j['h']! as int;
      final l = (j['l']! as List).cast<int>();
      final b = (j['b']! as List).cast<int>();
      final g = DotsBoxes._(
        w,
        h,
        List.of(l),
        List.of(b),
        j['t']! as int,
        j['last'] as int?,
      );
      if (l.length != (h + 1) * w + h * (w + 1) || b.length != w * h) {
        return null;
      }
      for (var i = 0; i < b.length; i++) {
        if ((b[i] >= 0) != (g.drawnAround(i) == 4)) return null;
      }
      return g;
    } catch (_) {
      return null;
    }
  }
}
