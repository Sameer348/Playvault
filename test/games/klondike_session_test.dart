import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/games/cards/klondike/klondike_module.dart';
import 'package:offline_games_platform/games/cards/klondike/logic/klondike_engine.dart';

KlondikeSession _session({int variant = 0, Map<String, dynamic>? saved}) =>
    KlondikeSession(
      GameLaunch(
        difficulty: Difficulty.medium,
        variant: variant,
        savedState: saved,
        hapticsEnabled: false,
      ),
    );

PileCard up(int suit, int rank) =>
    PileCard(PlayingCard(suit, rank), faceUp: true);

void main() {
  test('variant selects draw count', () {
    expect(_session().e.drawCount, 1);
    expect(_session(variant: 1).e.drawCount, 3);
  });

  test('tap moves an Ace to a foundation and auto-complete wins', () async {
    final s = _session();
    final e = s.e;
    e.stock.clear();
    e.waste.clear();
    for (final c in e.tableau) {
      c.clear();
    }
    for (var suit = 0; suit < 4; suit++) {
      for (var r = 13; r >= 1; r--) {
        e.tableau[suit].add(up(suit, r));
      }
    }
    final events = <GameEvent>[];
    s.events.listen(events.add);
    expect(s.tapCard(const PileRef(PileKind.tableau, 0), 1), isTrue);
    expect(e.foundations.any((f) => f.length == 1), isTrue);
    // Auto-complete runs on a timer.
    await Future<void>.delayed(const Duration(seconds: 8));
    expect(e.isWon, isTrue);
    expect(events.whereType<GameCompleted>().single.won, isTrue);
    expect(events.whereType<ScoreUpdated>().single.score, 520);
    s.dispose();
  });

  test('progress survives save and reload, but not across variants', () {
    final s = _session();
    s.tapStock();
    final saved = s.saveState();
    final again = _session(saved: saved);
    expect(again.e.waste.single.card, s.e.waste.single.card);
    expect(_session(variant: 1, saved: saved).e.waste, isEmpty);
  });

  testWidgets('tapping the stock deals a card; layout fits both orientations', (
    tester,
  ) async {
    for (final size in const [Size(390, 760), Size(860, 390)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      final s = _session();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Builder(builder: s.buildView)),
        ),
      );
      await tester.pump();
      final backs = find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == 'Face-down card',
      );
      final topLeft = [
        for (var i = 0; i < backs.evaluate().length; i++)
          tester.getRect(backs.at(i)),
      ].reduce((a, b) => a.top + a.left <= b.top + b.left ? a : b);
      await tester.tapAt(topLeft.center);
      await tester.pump(const Duration(milliseconds: 400));
      expect(s.e.waste, hasLength(1));
      expect(tester.takeException(), isNull);
      // Every card stays on screen.
      final cards = find.byType(AnimatedPositioned);
      for (var i = 0; i < cards.evaluate().length; i++) {
        final r = tester.getRect(cards.at(i));
        expect(r.bottom, lessThanOrEqualTo(size.height + 0.5));
        expect(r.right, lessThanOrEqualTo(size.width + 0.5));
      }
      s.dispose();
      await tester.pumpWidget(const SizedBox());
    }
    tester.view.reset();
  });

  testWidgets('screen readers reach each card and can tap the stock', (
    tester,
  ) async {
    final s = KlondikeSession(
      const GameLaunch(difficulty: Difficulty.medium, hapticsEnabled: false),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Builder(builder: s.buildView)),
      ),
    );
    final top = s.e.tableau[6].last.card.label;
    expect(find.bySemanticsLabel(top), findsOneWidget);
    final before = s.e.stock.length;
    tester.semantics.tap(find.semantics.byLabel('Face-down card').first);
    await tester.pump(const Duration(milliseconds: 400));
    expect(s.e.stock.length, lessThan(before));
    s.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('cards are drawn in pile order', (tester) async {
    for (var k = 0; k < 4; k++) {
      final s = KlondikeSession(
        const GameLaunch(difficulty: Difficulty.medium, hapticsEnabled: false),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Builder(builder: s.buildView)),
        ),
      );
      final drawn = [
        for (final w in tester.widgetList<AnimatedPositioned>(
          find.byType(AnimatedPositioned),
        ))
          (w.key! as ValueKey<int>).value,
      ];
      for (final col in s.e.tableau) {
        final at = [for (final c in col) drawn.indexOf(c.card.id)];
        for (var i = 1; i < at.length; i++) {
          expect(at[i], greaterThan(at[i - 1]));
        }
      }
      s.dispose();
      await tester.pumpWidget(const SizedBox());
    }
  });
}
