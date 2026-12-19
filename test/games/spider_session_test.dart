import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/games/cards/klondike/logic/klondike_engine.dart'
    show PlayingCard;
import 'package:offline_games_platform/games/cards/spider/logic/spider_engine.dart';
import 'package:offline_games_platform/games/cards/spider/spider_module.dart';

SpiderSession _session({
  Difficulty d = Difficulty.easy,
  Map<String, dynamic>? saved,
}) => SpiderSession(
  GameLaunch(difficulty: d, savedState: saved, hapticsEnabled: false),
  seed: 7,
);

void main() {
  testWidgets('dealing, a hinted move and undo work on screen', (tester) async {
    for (final size in const [Size(390, 700), Size(844, 390)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      final s = _session();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Builder(builder: s.buildView)),
        ),
      );
      await tester.tap(find.bySemanticsLabel('Stock, 5 deals left'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(s.g.dealsLeft, 4);
      expect(s.g.columns.every((c) => c.last.up), isTrue);
      final m = s.g.hint();
      if (m != null) {
        final card = s.g.columns[m.from][s.g.columns[m.from].length - m.count];
        await tester.tap(find.bySemanticsLabel(card.card.label).last);
        await tester.pump(const Duration(milliseconds: 400));
        expect(s.history, hasLength(2));
      }
      s.undo();
      if (m != null) s.undo();
      expect(s.g.dealsLeft, 5);
      expect(tester.takeException(), isNull);
      s.dispose();
      await tester.pumpWidget(const SizedBox());
    }
    tester.view.reset();
  });

  test('an empty column blocks dealing with a notice', () async {
    final s = _session();
    final events = <GameEvent>[];
    s.events.listen(events.add);
    s.g.columns[0].clear();
    s.tapStock();
    await Future<void>.delayed(Duration.zero);
    expect(events.whereType<GameNotice>().single.text, contains('empty'));
    s.dispose();
  });

  test('clearing the last run wins; progress resumes', () async {
    final s = _session(d: Difficulty.medium);
    final events = <GameEvent>[];
    s.events.listen(events.add);
    s.tapStock();
    final again = _session(d: Difficulty.medium, saved: s.saveState());
    expect(again.g.toJson(), s.g.toJson());
    expect(again.history, hasLength(1));
    // Seven runs done; the eighth is one Ace away.
    final g = s.g;
    for (final c in g.columns) {
      c.clear();
    }
    g.stock.clear();
    g.completed
      ..clear()
      ..addAll(List.filled(7, 0));
    for (var r = 13; r >= 2; r--) {
      g.columns[0].add(SpCard(r, PlayingCard(1, r), up: true));
    }
    g.columns[1].add(SpCard(1, const PlayingCard(1, 1), up: true));
    expect(s.tryMove(const SpMove(1, 1, 0)), isTrue);
    await Future<void>.delayed(Duration.zero);
    expect(events.whereType<GameCompleted>(), hasLength(1));
    expect(s.saveState()!.containsKey('current'), isFalse);
    s.dispose();
    again.dispose();
  });

  testWidgets('cards are drawn in pile order (face-up on top)', (tester) async {
    tester.view.physicalSize = const Size(440, 900);
    tester.view.devicePixelRatio = 1;
    for (final seed in [1, 2, 3, 7]) {
      final s = SpiderSession(
        const GameLaunch(difficulty: Difficulty.medium, hapticsEnabled: false),
        seed: seed,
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
      for (final col in s.g.columns) {
        final at = [for (final c in col) drawn.indexOf(c.uid)];
        for (var i = 1; i < at.length; i++) {
          expect(at[i], greaterThan(at[i - 1]), reason: 'seed $seed');
        }
      }
      s.dispose();
      await tester.pumpWidget(const SizedBox());
    }
    tester.view.reset();
  });
}
