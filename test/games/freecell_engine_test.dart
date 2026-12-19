import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/cards/freecell/logic/freecell_engine.dart';
import 'package:offline_games_platform/games/cards/klondike/logic/klondike_engine.dart'
    show PlayingCard;

FreeCell _empty() => FreeCell.fromJson({
  'cells': [-1, -1, -1, -1],
  'f': [
    for (var s = 0; s < 4; s++) [for (var r = 1; r <= 13; r++) s * 13 + r - 1],
  ],
  'c': List.generate(8, (_) => <int>[]),
  'm': 0,
})!;

/// Takes the given cards (by label-free id) off the foundations and lays
/// them in the given columns.
FreeCell _with(Map<int, List<PlayingCard>> cols) {
  final g = _empty();
  for (final e in cols.entries) {
    for (final c in e.value) {
      g.foundations[c.suit].remove(c);
      g.columns[e.key].add(c);
    }
  }
  return g;
}

void main() {
  test('deal: 52 cards, columns of 7 and 6', () {
    final g = FreeCell.deal(seed: 1);
    expect(g.columns.map((c) => c.length), [7, 7, 7, 7, 6, 6, 6, 6]);
    expect(FreeCell.fromJson(g.toJson()), isNotNull);
    final easy = FreeCell.deal(seed: 1, acesUp: true);
    for (final col in easy.columns) {
      final aceAt = col.indexWhere((c) => c.rank == 1);
      if (aceAt >= 0) {
        expect(col.sublist(aceAt).every((c) => c.rank == 1), isTrue);
      }
    }
    expect(FreeCell.deal(seed: 1, cellCount: 3).cells, hasLength(3));
  });

  test('building down in alternating colours', () {
    // 9♠ in column 0, 8♥ in column 1, 8♣ in column 2.
    final g = _with({
      0: [const PlayingCard(0, 9)],
      1: [const PlayingCard(1, 8)],
      2: [const PlayingCard(3, 8)],
    });
    const c = FcKind.column;
    expect(g.isLegal(const FcMove(FcRef(c, 1), 1, FcRef(c, 0))), isTrue);
    expect(g.isLegal(const FcMove(FcRef(c, 2), 1, FcRef(c, 0))), isFalse);
    expect(g.move(const FcMove(FcRef(c, 1), 1, FcRef(c, 0))), isTrue);
    expect(g.runLength(0), 2);
  });

  test('run size is limited by free cells and empty columns', () {
    final run = [
      const PlayingCard(0, 9),
      const PlayingCard(1, 8),
      const PlayingCard(0, 7),
      const PlayingCard(1, 6),
      const PlayingCard(0, 5),
    ];
    final g = _with({
      0: run,
      1: [const PlayingCard(2, 10)],
    });
    // 4 free cells, 6 empty columns: plenty.
    expect(g.capacity(const FcRef(FcKind.column, 1)), 5 * 64);
    // Fill every free cell and leave no empty columns.
    for (var c = 2; c < 8; c++) {
      g.columns[c].add(g.foundations[3].removeLast());
    }
    for (var i = 0; i < 4; i++) {
      g.cells[i] = g.foundations[3].removeLast();
    }
    expect(g.capacity(const FcRef(FcKind.column, 1)), 1);
    expect(
      g.isLegal(
        const FcMove(FcRef(FcKind.column, 0), 5, FcRef(FcKind.column, 1)),
      ),
      isFalse,
    );
    g.cells[0] = null;
    g.cells[1] = null;
    // Three free cells: runs of up to three.
    expect(g.capacity(const FcRef(FcKind.column, 1)), 3);
  });

  test('foundation moves, safe auto-moves and winning', () {
    final g = _with({
      0: [const PlayingCard(1, 13)],
    });
    expect(g.isWon, isFalse);
    final m = g.safeFoundationMove()!;
    expect(g.move(m), isTrue);
    expect(g.isWon, isTrue);
  });

  test('tap targets prefer the foundation, then columns, then cells', () {
    final g = _with({
      0: [const PlayingCard(0, 1)], // A♠ → foundation
      1: [const PlayingCard(1, 5)],
      2: [const PlayingCard(0, 6)],
    });
    g.foundations[0].clear(); // spades start from nothing
    expect(
      g.autoMove(const FcRef(FcKind.column, 0), 1)!.to.kind,
      FcKind.foundation,
    );
    expect(
      g.autoMove(const FcRef(FcKind.column, 1), 1)!.to,
      const FcRef(FcKind.column, 2),
    );
  });

  test('hint finds a move in a fresh deal; JSON rejects bad decks', () {
    final g = FreeCell.deal(seed: 3);
    expect(g.hint() ?? g.autoMove(const FcRef(FcKind.column, 0), 1), isNotNull);
    final bad = g.toJson();
    ((bad['c']! as List)[0] as List).add(0);
    expect(FreeCell.fromJson(bad), isNull);
  });
}
