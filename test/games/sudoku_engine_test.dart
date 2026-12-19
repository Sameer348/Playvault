import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/puzzle/sudoku/logic/sudoku_engine.dart';

bool _validSolution(List<int> g) {
  for (var i = 0; i < 81; i++) {
    if (g[i] < 1 || g[i] > 9) return false;
    for (final p in peers[i]) {
      if (g[p] == g[i]) return false;
    }
  }
  return true;
}

void main() {
  test('peers: 20 per cell', () {
    expect(peers.every((p) => p.length == 20), isTrue);
  });

  test('generated puzzles have one solution that matches', () {
    for (final (seed, clues) in [(1, 40), (2, 32), (3, 26), (4, 26)]) {
      final g = generateSudoku(clues: clues, seed: seed);
      expect(_validSolution(g.solution), isTrue);
      expect(SudokuSolver.count(g.puzzle), 1);
      final givens = g.puzzle.where((v) => v != 0).length;
      expect(givens, lessThanOrEqualTo(clues + 6), reason: 'seed $seed');
      for (var i = 0; i < 81; i++) {
        if (g.puzzle[i] != 0) expect(g.puzzle[i], g.solution[i]);
      }
      expect(SudokuSolver.solve(g.puzzle), g.solution);
    }
  });

  test('placing digits: right answers clear notes, wrong ones count', () {
    final e = SudokuEngine.generate(clues: 36, seed: 7);
    final empty = List.generate(81, (i) => i).where((i) => !e.isGiven(i));
    final a = empty.first;
    final d = e.solution[a];
    final peer = peers[a].firstWhere((p) => !e.isGiven(p));
    e.toggleNote(peer, d);
    expect(e.notes[peer] & (1 << d), isNot(0));
    expect(e.place(a, d), isTrue);
    expect(e.notes[peer] & (1 << d), 0);
    expect(e.mistakes, 0);

    final b = empty.elementAt(1);
    final wrong = e.solution[b] % 9 + 1;
    e.place(b, wrong);
    expect(e.mistakes, 1);
    expect(
      e.place(peers[0].firstWhere(e.isGiven, orElse: () => 0), 5),
      isFalse,
    );
  });

  test('conflicts show repeated digits', () {
    final e = SudokuEngine.generate(clues: 36, seed: 8);
    final given = List.generate(81, (i) => i).firstWhere(e.isGiven);
    final peer = peers[given].firstWhere((p) => !e.isGiven(p));
    e.place(peer, e.values[given]);
    expect(e.conflicts(peer), isTrue);
    expect(e.conflicts(given), isTrue);
  });

  test('hints and undo; filling every cell solves it', () {
    final e = SudokuEngine.generate(clues: 30, seed: 9);
    final first = e.hint()!;
    expect(e.values[first], e.solution[first]);
    expect(e.undo(), isTrue);
    expect(e.values[first], 0);
    while (e.hint() != null) {}
    expect(e.isSolved, isTrue);
    expect(e.hint(), isNull);
  });

  test('state survives JSON', () {
    final e = SudokuEngine.generate(clues: 32, seed: 10)..hint();
    final i = List.generate(81, (i) => i).firstWhere((i) => e.values[i] == 0);
    e.toggleNote(i, 4);
    final back = SudokuEngine.fromJson(e.toJson())!;
    expect(back.values, e.values);
    expect(back.notes, e.notes);
    expect(back.hintsUsed, 1);
  });
}
