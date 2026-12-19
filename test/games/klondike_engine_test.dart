import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/cards/klondike/logic/klondike_engine.dart';

PileRef t(int i) => PileRef(PileKind.tableau, i);
PileRef f(int i) => PileRef(PileKind.foundation, i);
PileCard up(int suit, int rank) =>
    PileCard(PlayingCard(suit, rank), faceUp: true);
PileCard down(int suit, int rank) => PileCard(PlayingCard(suit, rank));

KlondikeEngine _empty({int draw = 1}) {
  final e = KlondikeEngine.deal(drawCount: draw, seed: 1);
  e.stock.clear();
  e.waste.clear();
  for (final c in e.tableau) {
    c.clear();
  }
  return e;
}

void main() {
  test('deal: 28 tableau cards, top ones face up, 24 in stock, all unique', () {
    final e = KlondikeEngine.deal(seed: 42);
    for (var i = 0; i < 7; i++) {
      expect(e.tableau[i], hasLength(i + 1));
      expect(e.tableau[i].last.faceUp, isTrue);
      expect(e.tableau[i].where((c) => c.faceUp), hasLength(1));
    }
    expect(e.stock, hasLength(24));
    final ids = {
      for (final p in [e.stock, ...e.tableau])
        for (final c in p) c.card.id,
    };
    expect(ids, hasLength(52));
    expect(KlondikeEngine.deal(seed: 42).stock.first.card, e.stock.first.card);
  });

  test(
    'tableau accepts alternating colours one rank lower; empty only Kings',
    () {
      final e = _empty();
      e.tableau[0].add(up(0, 8)); // 8♠
      expect(e.accepts(t(0), [up(1, 7)]), isTrue); // 7♥
      expect(e.accepts(t(0), [up(3, 7)]), isFalse); // 7♣ same colour
      expect(e.accepts(t(0), [up(1, 6)]), isFalse);
      expect(e.accepts(t(1), [up(1, 12)]), isFalse);
      expect(e.accepts(t(1), [up(1, 13)]), isTrue);
    },
  );

  test('foundation builds up by suit from Ace', () {
    final e = _empty();
    expect(e.accepts(f(0), [up(2, 2)]), isFalse);
    expect(e.accepts(f(0), [up(2, 1)]), isTrue);
    e.foundations[0].add(up(2, 1));
    expect(e.accepts(f(0), [up(2, 2)]), isTrue);
    expect(e.accepts(f(0), [up(1, 2)]), isFalse);
  });

  test('moving a run flips the card underneath and scores', () {
    final e = _empty();
    e.tableau[0].addAll([down(0, 2), up(0, 9), up(1, 8)]);
    e.tableau[1].add(up(1, 10)); // 10♥ accepts 9♠
    expect(e.canPick(t(0), 2), isTrue);
    expect(e.move(KlondikeMove(t(0), 2, t(1))), isTrue);
    expect(e.tableau[1].map((c) => c.card.rank), [10, 9, 8]);
    expect(e.tableau[0].single.faceUp, isTrue);
    expect(e.score, 5);
    expect(e.undo(), isTrue);
    expect(e.tableau[0], hasLength(3));
    expect(e.tableau[0].first.faceUp, isFalse);
    expect(e.score, 0);
  });

  test('draw 3 moves three cards and recycling resets the stock', () {
    final e = KlondikeEngine.deal(drawCount: 3, seed: 7);
    e.draw();
    expect(e.waste, hasLength(3));
    expect(e.waste.every((c) => c.faceUp), isTrue);
    while (e.stock.isNotEmpty) {
      e.draw();
    }
    expect(e.waste, hasLength(24));
    e.draw(); // recycle
    expect(e.stock, hasLength(24));
    expect(e.waste, isEmpty);
    expect(e.stock.every((c) => !c.faceUp), isTrue);
  });

  test('auto-complete plays every remaining card home', () {
    final e = _empty();
    // Four columns, each a King→Ace run of one suit, all face up.
    for (var s = 0; s < 4; s++) {
      for (var r = 13; r >= 1; r--) {
        e.tableau[s].add(up(s, r));
      }
    }
    expect(e.canAutoComplete, isTrue);
    var guard = 0;
    while (!e.isWon && guard++ < 100) {
      expect(e.move(e.nextAutoMove()!), isTrue);
    }
    expect(e.isWon, isTrue);
    expect(e.score, 520);
  });

  test('hint suggests a foundation move first', () {
    final e = _empty();
    e.tableau[3].add(up(1, 1));
    final h = e.hint()!;
    expect(h.from, t(3));
    expect(h.to.kind, PileKind.foundation);
  });

  test('random games stay consistent: 52 unique cards after many moves', () {
    for (var seed = 0; seed < 30; seed++) {
      final e = KlondikeEngine.deal(seed: seed);
      for (var i = 0; i < 300; i++) {
        final h = e.hint();
        if (h != null) {
          expect(e.move(h), isTrue);
        } else if (!e.draw()) {
          break;
        }
        if (e.recycles > 3) break;
      }
      final restored = KlondikeEngine.fromJson(e.toJson())!;
      expect(restored.score, e.score);
      expect(
        restored.tableau.map((c) => c.length),
        e.tableau.map((c) => c.length),
      );
    }
  });
}
