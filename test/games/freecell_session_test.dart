import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/games/cards/freecell/freecell_module.dart';
import 'package:offline_games_platform/games/cards/freecell/logic/freecell_engine.dart';

FreeCellSession _session({
  Difficulty d = Difficulty.medium,
  Map<String, dynamic>? saved,
}) => FreeCellSession(
  GameLaunch(difficulty: d, savedState: saved, hapticsEnabled: false),
  seed: 11,
);

void main() {
  testWidgets('tapping a card moves it; drag to a free cell; undo', (
    tester,
  ) async {
    for (final size in const [Size(390, 700), Size(844, 390)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      final s = _session();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Builder(builder: s.buildView)),
        ),
      );
      final before = s.g.moves;
      // Tap the top card of column 1: it goes somewhere (a cell at worst).
      final top = s.g.columns[0].last;
      await tester.tap(find.bySemanticsLabel(top.label));
      await tester.pump(const Duration(milliseconds: 600));
      expect(s.g.moves, greaterThan(before));
      expect(s.g.columns[0].contains(top), isFalse);
      // Drag the next top card into an empty free cell.
      final next = s.g.columns[1].last;
      final emptyCell = s.g.cells.indexOf(null);
      await tester.timedDrag(
        find.bySemanticsLabel(next.label),
        tester.getCenter(find.bySemanticsLabel('Free cell ${emptyCell + 1}')) -
            tester.getCenter(find.bySemanticsLabel(next.label)),
        const Duration(milliseconds: 300),
      );
      await tester.pump(const Duration(milliseconds: 600));
      s.settle();
      expect(
        s.g.cells.contains(next) ||
            s.g.foundations.any((f) => f.contains(next)),
        isTrue,
      );
      s.undo();
      expect(s.g.columns[1].last, next);
      expect(tester.takeException(), isNull);
      s.dispose();
      await tester.pumpWidget(const SizedBox());
    }
    tester.view.reset();
  });

  test('hard has no hint; easy deals the aces up front', () {
    final hard = _session(d: Difficulty.hard);
    expect(hard.actions.map((a) => a.id), ['undo']);
    final easy = _session(d: Difficulty.easy);
    for (final col in easy.g.columns) {
      final i = col.indexWhere((c) => c.rank == 1);
      if (i >= 0) expect(col.sublist(i).every((c) => c.rank == 1), isTrue);
    }
    hard.dispose();
    easy.dispose();
  });

  test('a nearly won game finishes; a game in progress resumes', () async {
    final s = _session();
    final events = <GameEvent>[];
    s.events.listen(events.add);
    s.tryMove(s.g.autoMove(const FcRef(FcKind.column, 0), 1)!);
    s.settle();
    final again = _session(saved: s.saveState());
    expect(again.g.toJson(), s.g.toJson());
    expect(again.history, isNotEmpty);
    // Put every card home but the K♥, left in column 0.
    final won = FreeCell.fromJson({
      'cells': [-1, -1, -1, -1],
      'f': [
        for (var su = 0; su < 4; su++)
          [for (var r = 1; r <= (su == 1 ? 12 : 13); r++) su * 13 + r - 1],
      ],
      'c': [
        [25],
        ...List.generate(7, (_) => <int>[]),
      ],
      'm': 10,
    })!;
    s.game = won;
    s.settle();
    await Future<void>.delayed(Duration.zero);
    expect(events.whereType<GameCompleted>(), hasLength(1));
    s.dispose();
    again.dispose();
  });
}
