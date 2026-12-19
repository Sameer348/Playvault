/// Nonograms: fill cells so each row and column matches its run clues.
/// Pure Dart.
///
/// Puzzles are random pictures kept only when a line-by-line solver (no
/// guessing) fills them completely, which also proves the answer is unique.
library;

import 'dart:math';

/// Cell state for the player's board and for the solver.
enum Cell { empty, filled, marked }

class Nonogram {
  Nonogram._(this.rows, this.cols, this.solution, this.board);

  final int rows;
  final int cols;

  /// The picture, row-major.
  final List<bool> solution;

  /// The player's board.
  final List<Cell> board;

  static Nonogram generate(int rows, int cols, {int? seed}) {
    final rng = Random(seed);
    for (var attempt = 0; ; attempt++) {
      final density = 0.52 + rng.nextDouble() * 0.14;
      final pic = List.generate(rows * cols, (_) => rng.nextDouble() < density);
      // No blank rows or columns: they make dull, giveaway lines.
      var ok = true;
      for (var r = 0; r < rows && ok; r++) {
        ok = Iterable.generate(cols, (c) => pic[r * cols + c]).any((x) => x);
      }
      for (var c = 0; c < cols && ok; c++) {
        ok = Iterable.generate(rows, (r) => pic[r * cols + c]).any((x) => x);
      }
      if (!ok) continue;
      final g = Nonogram._(
        rows,
        cols,
        pic,
        List.filled(rows * cols, Cell.empty),
      );
      if (g.lineSolvable) return g;
    }
  }

  // ---- clues ----------------------------------------------------------------

  static List<int> runs(Iterable<bool> line) {
    final out = <int>[];
    var n = 0;
    for (final x in line) {
      if (x) {
        n++;
      } else if (n > 0) {
        out.add(n);
        n = 0;
      }
    }
    if (n > 0) out.add(n);
    return out;
  }

  List<bool> _row(List<bool> g, int r) => [
    for (var c = 0; c < cols; c++) g[r * cols + c],
  ];
  List<bool> _col(List<bool> g, int c) => [
    for (var r = 0; r < rows; r++) g[r * cols + c],
  ];

  List<int> rowClue(int r) => runs(_row(solution, r));
  List<int> colClue(int c) => runs(_col(solution, c));

  List<bool> get _filled => [for (final b in board) b == Cell.filled];

  /// The player's filled cells in row [r] already match its clue.
  bool rowDone(int r) => _eq(runs(_row(_filled, r)), rowClue(r));
  bool colDone(int c) => _eq(runs(_col(_filled, c)), colClue(c));

  static bool _eq(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Solved when every row and column matches its clue (the answer is
  /// unique, so this is the picture).
  bool get isSolved {
    for (var r = 0; r < rows; r++) {
      if (!rowDone(r)) return false;
    }
    for (var c = 0; c < cols; c++) {
      if (!colDone(c)) return false;
    }
    return true;
  }

  // ---- player ---------------------------------------------------------------

  void set(int i, Cell v) => board[i] = v;

  /// Fills one cell the player has wrong or left empty, with the right
  /// answer. Returns its index, or null when nothing is left to fix.
  int? hint(Random rng) {
    final wrong = [
      for (var i = 0; i < board.length; i++)
        if ((board[i] == Cell.filled) != solution[i]) i,
    ];
    if (wrong.isEmpty) return null;
    // Prefer filling a missing cell over clearing a wrong one.
    final missing = wrong.where((i) => solution[i]).toList();
    final i = (missing.isEmpty
        ? wrong
        : missing)[rng.nextInt((missing.isEmpty ? wrong : missing).length)];
    board[i] = solution[i] ? Cell.filled : Cell.marked;
    return i;
  }

  // ---- solver ---------------------------------------------------------------

  bool get lineSolvable {
    final known = List<bool?>.filled(rows * cols, null);
    var changed = true;
    while (changed) {
      changed = false;
      for (var r = 0; r < rows; r++) {
        final idx = [for (var c = 0; c < cols; c++) r * cols + c];
        if (_solveLine(rowClue(r), idx, known)) changed = true;
      }
      for (var c = 0; c < cols; c++) {
        final idx = [for (var r = 0; r < rows; r++) r * cols + c];
        if (_solveLine(colClue(c), idx, known)) changed = true;
      }
    }
    return known.every((k) => k != null);
  }

  /// Fixes every cell of the line that is the same in all placements of
  /// [clue] consistent with [known]. Returns true if anything changed.
  static bool _solveLine(List<int> clue, List<int> idx, List<bool?> known) {
    final n = idx.length;
    final cur = [for (final i in idx) known[i]];
    if (!cur.contains(null)) return false;
    List<bool>? always;
    List<bool>? never; // cells empty in every placement
    final line = List<bool>.filled(n, false);

    void place(int k, int start) {
      if (k == clue.length) {
        for (var p = start; p < n; p++) {
          if (cur[p] == true) return;
        }
        final full = List.of(line);
        for (var p = start; p < n; p++) {
          full[p] = false;
        }
        if (always == null) {
          always = List.of(full);
          never = [for (final x in full) !x];
        } else {
          for (var p = 0; p < n; p++) {
            always![p] = always![p] && full[p];
            never![p] = never![p] && !full[p];
          }
        }
        return;
      }
      final len = clue[k];
      final rest = clue.skip(k + 1).fold<int>(0, (a, b) => a + b + 1);
      for (var s = start; s + len + rest <= n; s++) {
        // Cells skipped before the run must be allowed empty.
        if (s > start && cur[s - 1] == true) break;
        var fits = true;
        for (var p = s; p < s + len; p++) {
          if (cur[p] == false) {
            fits = false;
            break;
          }
        }
        if (!fits) continue;
        if (s + len < n && cur[s + len] == true) continue;
        for (var p = start; p < s; p++) {
          line[p] = false;
        }
        for (var p = s; p < s + len; p++) {
          line[p] = true;
        }
        if (s + len < n) line[s + len] = false;
        place(k + 1, s + len + 1);
      }
    }

    place(0, 0);
    if (always == null) return false; // contradiction; cannot happen here
    var changed = false;
    for (var p = 0; p < n; p++) {
      if (cur[p] != null) continue;
      if (always![p]) {
        known[idx[p]] = true;
        changed = true;
      } else if (never![p]) {
        known[idx[p]] = false;
        changed = true;
      }
    }
    return changed;
  }

  // ---- JSON -----------------------------------------------------------------

  Map<String, Object?> toJson() => {
    'r': rows,
    'c': cols,
    's': solution.map((x) => x ? '1' : '0').join(),
    'b': board.map((x) => x.index).join(),
  };

  static Nonogram? fromJson(Map<String, Object?> j) {
    try {
      final r = j['r']! as int, c = j['c']! as int;
      final s = j['s']! as String, b = j['b']! as String;
      if (s.length != r * c || b.length != r * c) return null;
      return Nonogram._(
        r,
        c,
        [for (final ch in s.split('')) ch == '1'],
        [for (final ch in b.split('')) Cell.values[int.parse(ch)]],
      );
    } catch (_) {
      return null;
    }
  }
}
