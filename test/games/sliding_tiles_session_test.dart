import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/games/puzzle/sliding_tiles/logic/sliding_engine.dart';
import 'package:offline_games_platform/games/puzzle/sliding_tiles/sliding_tiles_module.dart';

SlidingTilesSession _session({
  Difficulty d = Difficulty.medium,
  Map<String, dynamic>? saved,
}) => SlidingTilesSession(
  GameLaunch(difficulty: d, savedState: saved, hapticsEnabled: false),
  seed: 4,
);

void main() {
  testWidgets('tapping a tile next to the gap moves it, both orientations', (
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
      final b = s.p.blank;
      final next = b % 4 == 0 ? b + 1 : b - 1;
      final number = s.p.tiles[next];
      await tester.tap(find.bySemanticsLabel(RegExp('^Tile $number(,|\$)')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(s.p.tiles[b], number);
      expect(s.p.moves, 1);
      expect(tester.takeException(), isNull);
      s.dispose();
      await tester.pumpWidget(const SizedBox());
    }
    tester.view.reset();
  });

  test('solving reports moves; an unfinished board resumes', () async {
    final s = _session(d: Difficulty.easy);
    final events = <GameEvent>[];
    s.events.listen(events.add);
    // Put the board one slide from solved.
    s.puzzle = SlidingPuzzle.fromJson({
      'n': 3,
      't': [1, 2, 3, 4, 5, 6, 7, 0, 8],
      'm': 0,
    });
    s.tapCell(8);
    await Future<void>.delayed(Duration.zero);
    final done = events.whereType<GameCompleted>().single;
    expect(done.score, 1);

    final t = _session();
    final b = t.p.blank;
    t.tapCell(b % 4 == 0 ? b + 1 : b - 1);
    final again = _session(saved: t.saveState());
    expect(again.p.tiles, t.p.tiles);
    expect(again.p.moves, 1);
    s.dispose();
    t.dispose();
    again.dispose();
  });
}
