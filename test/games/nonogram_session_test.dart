import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/games/puzzle/nonogram/logic/nonogram_engine.dart';
import 'package:offline_games_platform/games/puzzle/nonogram/nonogram_module.dart';

NonogramSession _session({
  Difficulty d = Difficulty.hard,
  Map<String, dynamic>? saved,
}) => NonogramSession(
  GameLaunch(difficulty: d, savedState: saved, hapticsEnabled: false),
  seed: 5,
);

void main() {
  testWidgets('tap fills, drag fills a run, mark mode puts crosses', (
    tester,
  ) async {
    for (final size in const [
      Size(320, 560),
      Size(390, 700),
      Size(844, 390),
      Size(667, 340),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      final s = _session();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Builder(builder: s.buildView)),
        ),
      );
      final c00 = find.bySemanticsLabel('Row 1, column 1, empty');
      final c03 = find.bySemanticsLabel('Row 1, column 4, empty');
      final a = tester.getCenter(c00), b = tester.getCenter(c03);
      await tester.tap(c00);
      await tester.pump();
      expect(s.g.board[0], Cell.filled);
      await tester.timedDragFrom(
        tester.getCenter(find.bySemanticsLabel('Row 2, column 1, empty')),
        b - a,
        const Duration(milliseconds: 300),
      );
      await tester.pump();
      expect(s.g.board.sublist(10, 14), everyElement(Cell.filled));
      s.toggleMark();
      await tester.tap(find.bySemanticsLabel('Row 3, column 1, empty'));
      await tester.pump();
      expect(s.g.board[20], Cell.marked);
      expect(tester.takeException(), isNull);
      s.dispose();
      await tester.pumpWidget(const SizedBox());
    }
    tester.view.reset();
  });

  test('filling the picture completes the game; progress resumes', () async {
    final s = _session(d: Difficulty.easy);
    final events = <GameEvent>[];
    s.events.listen(events.add);
    s.paint(0, s.targetFor(0));
    final again = _session(d: Difficulty.easy, saved: s.saveState());
    expect(again.g.board, s.g.board);
    for (var i = 0; i < s.g.board.length; i++) {
      if (s.g.solution[i] && s.g.board[i] != Cell.filled) {
        s.paint(i, Cell.filled);
      } else if (!s.g.solution[i] && s.g.board[i] == Cell.filled) {
        s.paint(i, Cell.empty);
      }
    }
    await Future<void>.delayed(Duration.zero);
    expect(events.whereType<GameCompleted>(), hasLength(1));
    expect(s.saveState()!.containsKey('current'), isFalse);
    s.dispose();
    again.dispose();
  });

  test('HUD clock shows hint penalties and resumed time', () {
    final s = _session(d: Difficulty.easy);
    expect(s.elapsedSeconds, 0);
    s.hint();
    expect(s.elapsedSeconds, 20);
    final again = _session(d: Difficulty.easy, saved: s.saveState());
    expect(again.elapsedSeconds, greaterThanOrEqualTo(20));
    s.dispose();
    again.dispose();
  });
}
