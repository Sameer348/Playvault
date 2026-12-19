import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/word/word_search/logic/word_search_engine.dart';

void main() {
  test('every bundled word is plain upper-case letters', () {
    for (final list in wordThemes.values) {
      for (final w in list) {
        expect(w, matches(RegExp(r'^[A-Z]{3,8}$')), reason: w);
      }
      expect(list.toSet(), hasLength(list.length));
    }
  });

  test('generated puzzles hold each word exactly once', () {
    for (var seed = 0; seed < 40; seed++) {
      final g = WordSearch.generate(
        rows: 12,
        cols: 12,
        count: 10,
        directions: 8,
        seed: seed,
      );
      expect(g.words, hasLength(10));
      for (final w in g.words) {
        final letters = g.cellsOf(w).map((i) => g.grid[i]).join();
        expect(letters, w.word);
      }
    }
  });

  test('easy puzzles only run right or down', () {
    final g = WordSearch.generate(
      rows: 8,
      cols: 8,
      count: 6,
      directions: 2,
      seed: 3,
    );
    for (final w in g.words) {
      expect([(0, 1), (1, 0)], contains((w.dr, w.dc)));
    }
  });

  test('selecting a word either way round finds it once', () {
    final g = WordSearch.generate(
      rows: 10,
      cols: 10,
      count: 8,
      directions: 4,
      seed: 7,
    );
    final cells = g.cellsOf(g.words[0]);
    expect(g.select(cells.last, cells.first), 0);
    expect(g.select(cells.first, cells.last), isNull);
    expect(g.found, [0]);
    // A bent selection is not a line.
    expect(g.line(0, 12), isNull);
    for (var i = 1; i < g.words.length; i++) {
      final c = g.cellsOf(g.words[i]);
      g.select(c.first, c.last);
    }
    expect(g.isComplete, isTrue);
  });

  test('JSON round trip and corrupt data', () {
    final g = WordSearch.generate(
      rows: 8,
      cols: 8,
      count: 6,
      directions: 2,
      seed: 1,
    );
    final c = g.cellsOf(g.words[2]);
    g.select(c.first, c.last);
    final back = WordSearch.fromJson(g.toJson())!;
    expect(back.grid, g.grid);
    expect(back.found, [2]);
    final bad = g.toJson()..['g'] = 'A' * 64;
    expect(WordSearch.fromJson(bad), isNull);
  });
}
