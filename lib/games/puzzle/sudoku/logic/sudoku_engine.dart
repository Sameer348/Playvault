/// Sudoku generator, solver and play state. Pure Dart, unit-testable.
///
/// Cells are indexed 0..80 in reading order; 0 means empty. Every generated
/// puzzle has exactly one solution (checked by [SudokuSolver.count]).
library;

import 'dart:math';

int rowOf(int i) => i ~/ 9;
int colOf(int i) => i % 9;
int boxOf(int i) => (rowOf(i) ~/ 3) * 3 + colOf(i) ~/ 3;

/// The 20 cells that share a row, column or box with each cell.
final List<List<int>> peers = List.generate(81, (i) {
  return [
    for (var j = 0; j < 81; j++)
      if (j != i &&
          (rowOf(j) == rowOf(i) ||
              colOf(j) == colOf(i) ||
              boxOf(j) == boxOf(i)))
        j,
  ];
});

abstract final class SudokuSolver {
  /// Number of solutions of [grid], counting no further than [limit].
  static int count(List<int> grid, {int limit = 2}) {
    final g = List.of(grid);
    var found = 0;
    bool search() {
      // Most constrained empty cell first.
      var best = -1, bestMask = 0, bestCount = 10;
      for (var i = 0; i < 81; i++) {
        if (g[i] != 0) continue;
        final m = _candidates(g, i);
        final n = _bits(m);
        if (n < bestCount) {
          best = i;
          bestMask = m;
          bestCount = n;
          if (n <= 1) break;
        }
      }
      if (best < 0) return ++found >= limit;
      for (var d = 1; d <= 9; d++) {
        if (bestMask & (1 << d) == 0) continue;
        g[best] = d;
        if (search()) return true;
      }
      g[best] = 0;
      return false;
    }

    search();
    return found;
  }

  /// A solution of [grid] (the first found), or null.
  static List<int>? solve(List<int> grid, {Random? rng}) {
    final g = List.of(grid);
    bool search() {
      var best = -1, bestMask = 0, bestCount = 10;
      for (var i = 0; i < 81; i++) {
        if (g[i] != 0) continue;
        final m = _candidates(g, i);
        final n = _bits(m);
        if (n < bestCount) {
          best = i;
          bestMask = m;
          bestCount = n;
          if (n <= 1) break;
        }
      }
      if (best < 0) return true;
      final digits = [
        for (var d = 1; d <= 9; d++)
          if (bestMask & (1 << d) != 0) d,
      ];
      if (rng != null) digits.shuffle(rng);
      for (final d in digits) {
        g[best] = d;
        if (search()) return true;
      }
      g[best] = 0;
      return false;
    }

    return search() ? g : null;
  }

  static int _candidates(List<int> g, int i) {
    var used = 0;
    for (final p in peers[i]) {
      used |= 1 << g[p];
    }
    return ~used & 0x3FE; // bits 1..9
  }

  static int _bits(int m) {
    var n = 0;
    while (m != 0) {
      m &= m - 1;
      n++;
    }
    return n;
  }
}

/// Builds a puzzle with a unique solution and about [clues] givens.
({List<int> puzzle, List<int> solution}) generateSudoku({
  required int clues,
  int? seed,
}) {
  final rng = Random(seed);
  final solution = SudokuSolver.solve(List.filled(81, 0), rng: rng)!;
  final puzzle = List.of(solution);
  // Remove cells in symmetric pairs while the solution stays unique.
  final order = List.generate(41, (i) => i)..shuffle(rng);
  var filled = 81;
  for (final i in order) {
    if (filled <= clues) break;
    final j = 80 - i;
    final a = puzzle[i], b = puzzle[j];
    puzzle[i] = 0;
    puzzle[j] = 0;
    if (SudokuSolver.count(puzzle) == 1) {
      filled -= i == j ? 1 : 2;
    } else {
      puzzle[i] = a;
      puzzle[j] = b;
    }
  }
  return (puzzle: puzzle, solution: solution);
}

class SudokuEngine {
  SudokuEngine({required this.puzzle, required this.solution})
    : values = List.of(puzzle),
      notes = List.filled(81, 0);

  factory SudokuEngine.generate({required int clues, int? seed}) {
    final g = generateSudoku(clues: clues, seed: seed);
    return SudokuEngine(puzzle: g.puzzle, solution: g.solution);
  }

  final List<int> puzzle;
  final List<int> solution;
  final List<int> values;

  /// Pencil marks per cell, as bits 1..9.
  final List<int> notes;
  int mistakes = 0;
  int hintsUsed = 0;
  final List<List<int>> _undo = [];

  bool isGiven(int i) => puzzle[i] != 0;
  bool get canUndo => _undo.isNotEmpty;
  bool get isSolved {
    for (var i = 0; i < 81; i++) {
      if (values[i] != solution[i]) return false;
    }
    return true;
  }

  /// True when [i] holds a digit that repeats in its row, column or box.
  bool conflicts(int i) {
    final v = values[i];
    if (v == 0) return false;
    for (final p in peers[i]) {
      if (values[p] == v) return true;
    }
    return false;
  }

  /// How many of digit [d] are placed (for greying out the number pad).
  int placed(int d) => values.where((v) => v == d).length;

  void _push(int i) {
    _undo.add([i, values[i], notes[i], mistakes]);
    if (_undo.length > 300) _undo.removeAt(0);
  }

  /// Writes [d] into cell [i]. A digit that differs from the solution
  /// counts as a mistake (it stays, shown in red, until changed).
  bool place(int i, int d) {
    if (isGiven(i) || values[i] == d) return false;
    _push(i);
    values[i] = d;
    notes[i] = 0;
    if (d != solution[i]) {
      mistakes++;
    } else {
      // The digit is now settled: drop it from the peers' pencil marks.
      for (final p in peers[i]) {
        notes[p] &= ~(1 << d);
      }
    }
    return true;
  }

  bool toggleNote(int i, int d) {
    if (isGiven(i) || values[i] != 0) return false;
    _push(i);
    notes[i] ^= 1 << d;
    return true;
  }

  bool erase(int i) {
    if (isGiven(i) || (values[i] == 0 && notes[i] == 0)) return false;
    _push(i);
    values[i] = 0;
    notes[i] = 0;
    return true;
  }

  /// Fills the cell with its answer (the selected cell, or any empty or
  /// wrong one). Returns the cell filled, or null when solved.
  int? hint([int? preferred]) {
    int? target;
    if (preferred != null &&
        !isGiven(preferred) &&
        values[preferred] != solution[preferred]) {
      target = preferred;
    } else {
      for (var i = 0; i < 81; i++) {
        if (values[i] != solution[i]) {
          target = i;
          break;
        }
      }
    }
    if (target == null) return null;
    _push(target);
    values[target] = solution[target];
    notes[target] = 0;
    for (final p in peers[target]) {
      notes[p] &= ~(1 << solution[target]);
    }
    hintsUsed++;
    return target;
  }

  bool undo() {
    if (_undo.isEmpty) return false;
    final u = _undo.removeLast();
    values[u[0]] = u[1];
    notes[u[0]] = u[2];
    // Mistakes stay counted; undo doesn't erase them from the record.
    return true;
  }

  Map<String, Object?> toJson() => {
    'v': 1,
    'p': puzzle.join(),
    's': solution.join(),
    'val': values.join(),
    'n': notes,
    'm': mistakes,
    'h': hintsUsed,
  };

  static SudokuEngine? fromJson(Map<String, Object?> j) {
    try {
      if (j['v'] != 1) return null;
      List<int> digits(String s) => [
        for (final ch in s.split('')) int.parse(ch),
      ];
      final e = SudokuEngine(
        puzzle: digits(j['p']! as String),
        solution: digits(j['s']! as String),
      );
      final v = digits(j['val']! as String);
      final n = (j['n']! as List).cast<int>();
      if (e.puzzle.length != 81 ||
          e.solution.length != 81 ||
          v.length != 81 ||
          n.length != 81) {
        return null;
      }
      for (var i = 0; i < 81; i++) {
        if (e.puzzle[i] != 0 &&
            (e.puzzle[i] != e.solution[i] || v[i] != e.puzzle[i])) {
          return null;
        }
        e.values[i] = v[i];
        e.notes[i] = n[i];
      }
      e.mistakes = j['m']! as int;
      e.hintsUsed = j['h']! as int;
      return e;
    } catch (_) {
      return null;
    }
  }
}
