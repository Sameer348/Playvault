import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/games/puzzle/minesweeper/logic/minesweeper_engine.dart';
import 'package:offline_games_platform/games/puzzle/minesweeper/minesweeper_module.dart';

MinesweeperSession _session({
  Difficulty d = Difficulty.easy,
  Map<String, dynamic>? saved,
}) => MinesweeperSession(
  GameLaunch(difficulty: d, savedState: saved, hapticsEnabled: false),
  seed: 11,
);

void main() {
  test('difficulty sets the field size', () {
    expect(_session().e.rows, 9);
    final hard = _session(d: Difficulty.hard).e;
    expect((hard.rows, hard.cols, hard.mines), (18, 12, 45));
  });

  test('clearing the field reports the time as the score', () async {
    final s = _session();
    final events = <GameEvent>[];
    s.events.listen(events.add);
    s.tap(4, 4);
    for (var r = 0; r < 9; r++) {
      for (var c = 0; c < 9; c++) {
        if (!s.e.isMine(r, c)) s.tap(r, c);
      }
    }
    await Future<void>.delayed(Duration.zero);
    final done = events.whereType<GameCompleted>().single;
    expect(done.won, isTrue);
    expect(done.score, greaterThanOrEqualTo(1));
    expect(s.saveState()!.containsKey('current'), isFalse);
  });

  test('flag mode turns taps into flags; a mine loses', () async {
    final s = _session();
    final events = <GameEvent>[];
    s.events.listen(events.add);
    s.tap(4, 4);
    final mine = [
      for (var r = 0; r < 9; r++)
        for (var c = 0; c < 9; c++)
          if (s.e.isMine(r, c)) (r, c),
    ].first;
    s.actions.single.onPressed();
    expect(s.actions.single.active.value, isTrue);
    s.tap(mine.$1, mine.$2);
    expect(s.e.state(mine.$1, mine.$2), CellState.flagged);
    s.actions.single.onPressed();
    s.flag(mine.$1, mine.$2); // unflag
    s.tap(mine.$1, mine.$2);
    await Future<void>.delayed(Duration.zero);
    expect(events.whereType<GameCompleted>().single.won, isFalse);
  });

  test('a game in progress is restored with its time', () {
    final s = _session(d: Difficulty.medium);
    s.tap(5, 5);
    final saved = s.saveState()!;
    final again = _session(d: Difficulty.medium, saved: saved);
    expect(again.e.revealedCount, s.e.revealedCount);
    expect(_session(saved: saved).e.status, SweepStatus.ready);
  });

  testWidgets('tapping the board opens squares in both orientations', (
    tester,
  ) async {
    for (final size in const [Size(390, 640), Size(820, 390)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      final s = _session(d: Difficulty.medium);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Builder(builder: s.buildView)),
        ),
      );
      await tester.tap(find.byType(CustomPaint).last);
      await tester.pump();
      expect(s.e.revealedCount, greaterThan(1));
      final hidden = [
        for (var r = 0; r < s.e.rows; r++)
          for (var c = 0; c < s.e.cols; c++)
            if (s.e.state(r, c) == CellState.hidden) (r, c),
      ];
      expect(hidden, isNotEmpty);
      expect(tester.takeException(), isNull);
      s.dispose();
      await tester.pumpWidget(const SizedBox());
    }
    tester.view.reset();
  });
}
