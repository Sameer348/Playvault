import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/cards/klondike/logic/klondike_engine.dart'
    show PlayingCard;
import 'package:offline_games_platform/games/cards/spider/logic/spider_engine.dart';

SpCard _c(int uid, int suit, int rank) =>
    SpCard(uid, PlayingCard(suit, rank), up: true);

void main() {
  test('the deal: 54 on the table, 50 in the stock, tops face up', () {
    for (final suits in [1, 2, 4]) {
      final g = Spider.deal(suits: suits, seed: 1);
      expect(g.columns.map((c) => c.length), [6, 6, 6, 6, 5, 5, 5, 5, 5, 5]);
      expect(g.stock, hasLength(50));
      expect(g.dealsLeft, 5);
      for (final c in g.columns) {
        expect(c.last.up, isTrue);
        expect(c.where((x) => x.up), hasLength(1));
      }
      final used = {
        for (final c in [...g.columns, g.stock])
          for (final x in c) x.card.suit,
      };
      expect(used, hasLength(suits));
      expect(Spider.fromJson(g.toJson()), isNotNull);
    }
  });

  test('runs move only when they are one suit', () {
    final g = Spider.deal(seed: 2, suits: 4);
    for (final c in g.columns) {
      c.clear();
    }
    g.columns[0].addAll([_c(0, 0, 9), _c(1, 0, 8), _c(2, 1, 7)]);
    g.columns[1].add(_c(3, 3, 10));
    expect(g.runLength(0), 1); // 7♥ on 8♠ breaks the suit
    expect(g.canPick(0, 2), isFalse);
    g.columns[0].removeLast();
    expect(g.runLength(0), 2);
    // Any suit can go on a card one higher.
    expect(g.move(const SpMove(0, 2, 1)), -1);
    expect(g.columns[1].map((x) => x.card.rank), [10, 9, 8]);
  });

  test('a King-to-Ace run of one suit is removed and scores', () {
    final g = Spider.deal(seed: 3);
    for (final c in g.columns) {
      c.clear();
    }
    g.columns[0].add(_c(200, 2, 5));
    for (var r = 13; r >= 2; r--) {
      g.columns[0].add(_c(100 + r, 0, r));
    }
    g.columns[1].add(_c(99, 0, 1));
    final before = g.score;
    expect(g.move(const SpMove(1, 1, 0)), 0);
    expect(g.completed, [0]);
    expect(g.columns[0].single.card.rank, 5);
    expect(g.score, before - 1 + 100);
  });

  test('dealing needs every column filled and runs out', () {
    final g = Spider.deal(seed: 4);
    g.columns[3].clear();
    expect(g.deal(), isNull);
    expect(g.dealBlocker, contains('empty'));
    g.columns[3].add(_c(500, 0, 5));
    for (var i = 0; i < 5; i++) {
      expect(g.deal(), isNotNull);
    }
    expect(g.stock, isEmpty);
    expect(g.deal(), isNull);
  });

  test('random play keeps all 104 cards; hints and taps are legal', () {
    final rng = Random(5);
    for (var k = 0; k < 10; k++) {
      final g = Spider.deal(suits: 2, seed: k);
      for (var step = 0; step < 300; step++) {
        final h = g.hint();
        if (h != null && rng.nextDouble() < 0.8) {
          expect(g.isLegal(h), isTrue);
          g.move(h);
        } else if (g.deal() == null) {
          final c = rng.nextInt(10);
          final m = g.autoMove(c, max(1, g.runLength(c)));
          if (m != null) g.move(m);
        }
        final n =
            [...g.columns, g.stock].fold<int>(0, (a, c) => a + c.length) +
            g.completed.length * 13;
        expect(n, 104);
      }
      expect(Spider.fromJson(g.toJson())!.toJson(), g.toJson());
    }
  });

  test('hints never shuffle a run between two equal parents', () {
    final g = Spider.deal(seed: 6);
    for (final c in g.columns) {
      c.clear();
    }
    g.columns[0].addAll([_c(0, 0, 6), _c(1, 0, 5)]);
    g.columns[1].add(_c(2, 0, 6));
    for (var c = 2; c < 10; c++) {
      g.columns[c].add(_c(10 + c, 0, 13));
    }
    expect(g.hint(), isNull);
  });
}
