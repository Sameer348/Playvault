import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/games/arrow/arrow_escape/arrow_escape_module.dart';
import 'package:offline_games_platform/games/arrow/arrow_escape/logic/arrow_model.dart';
import 'package:offline_games_platform/games/arrow/arrow_escape/logic/game_state.dart';
import 'package:offline_games_platform/games/arrow/arrow_escape/logic/level_generator.dart';
import 'package:offline_games_platform/games/arrow/arrow_escape/logic/puzzle_solver.dart';

ArrowEscapeSession _session([
  Map<String, dynamic>? saved,
  Difficulty d = Difficulty.easy,
]) => ArrowEscapeSession(
  GameLaunch(difficulty: d, savedState: saved, hapticsEnabled: false),
);

void main() {
  test('difficulty picks the starting level', () {
    expect(_session().level.id, 1);
    expect(_session(null, Difficulty.medium).level.id, 301);
    expect(_session(null, Difficulty.hard).level.id, 601);
  });

  test('generated levels across all worlds are solvable', () {
    for (var id = 1; id <= 1000; id += 37) {
      final l = LevelGenerator.generateCampaignLevel(id);
      expect(
        PuzzleSolver.solve(l.width, l.height, l.arrows),
        isNotNull,
        reason: 'level $id',
      );
    }
  });

  test('playing the solution completes the level and advances', () async {
    final s = _session();
    final events = <GameEvent>[];
    s.events.listen(events.add);
    for (final id in s.level.solution) {
      s.tapArrow(id);
      s.settle();
    }
    await Future<void>.delayed(Duration.zero);
    final done = events.whereType<GameCompleted>().single;
    expect(done.won, isTrue);
    expect(done.canContinue, isTrue);
    expect(events.whereType<ScoreUpdated>().single.score, 1);

    // Exiting right after the win must not roll progress back.
    expect(s.saveState()!['next']['easy'], 2);
    s.nextRound();
    expect(s.level.id, 2);
    s.dispose();
  });

  test('three blocked taps lose the level', () async {
    final s = _session(null, Difficulty.medium);
    final free = PuzzleSolver.freeArrows(
      s.level.width,
      s.level.height,
      s.level.arrows,
    ).toSet();
    final blocked = s.level.arrows.firstWhere((a) => !free.contains(a.id));
    final events = <GameEvent>[];
    s.events.listen(events.add);
    for (var i = 0; i < 3; i++) {
      s.tapArrow(blocked.id);
      s.settle();
    }
    await Future<void>.delayed(Duration.zero);
    expect(s.engine.phase, GamePhase.failed);
    expect(events.whereType<GameCompleted>().single.won, isFalse);
    s.dispose();
  });

  test('in-progress level survives save and reload', () {
    final s = _session();
    final first = s.level.solution.first;
    s.tapArrow(first);
    s.settle();
    final saved = s.saveState()!;
    final again = _session(saved);
    expect(again.level.id, s.level.id);
    expect(again.engine.isActive(first), isFalse);
    expect(again.engine.removedArrows, 1);
  });

  testWidgets('tapping a free arrow on the board animates it out', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final s = _session();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Builder(builder: s.buildView)),
      ),
    );
    final level = s.level;
    final id = level.solution.first;
    final arrow = level.arrows.firstWhere((a) => a.id == id);

    // Board is centered; compute the cell size the same way the view does.
    final box = tester.getRect(find.byType(CustomPaint).last);
    final cell = box.width / level.width;
    Offset at(GridPos p) =>
        box.topLeft + Offset((p.x + 0.5) * cell, (p.y + 0.5) * cell);
    await tester.tapAt(at(arrow.head));
    await tester.pump();
    expect(s.engine.isActive(id), isFalse);
    // Pulse animation repeats forever, so advance time manually.
    await tester.pump(const Duration(seconds: 1));
    expect(s.engine.phase, GamePhase.ready);
    expect(
      s.hud.value.detail,
      contains('${level.arrows.length - 1} arrows left'),
    );
  });
}
