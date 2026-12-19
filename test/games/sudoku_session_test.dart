import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/games/puzzle/sudoku/sudoku_module.dart';

SudokuSession _session({
  Difficulty d = Difficulty.easy,
  Map<String, dynamic>? saved,
}) => SudokuSession(
  GameLaunch(difficulty: d, savedState: saved, hapticsEnabled: false),
  seed: 21,
);

void main() {
  test('entering every answer solves the puzzle once', () async {
    final s = _session(d: Difficulty.hard);
    final events = <GameEvent>[];
    s.events.listen(events.add);
    for (var i = 0; i < 81; i++) {
      if (s.e.isGiven(i)) continue;
      s.select(i);
      s.input(s.e.solution[i]);
    }
    await Future<void>.delayed(Duration.zero);
    final done = events.whereType<GameCompleted>().single;
    expect(done.won, isTrue);
    expect(done.message, contains('0 mistakes'));
    expect(s.saveState()!.containsKey('current'), isFalse);
    s.dispose();
  });

  test('notes mode, erase, undo and hint through the actions', () {
    final s = _session();
    final i = List.generate(81, (i) => i).firstWhere((i) => !s.e.isGiven(i));
    s.select(i);
    s.actions.firstWhere((a) => a.id == 'notes').onPressed();
    s.input(3);
    expect(s.e.notes[i] & (1 << 3), isNot(0));
    s.actions.firstWhere((a) => a.id == 'notes').onPressed();
    final wrong = s.e.solution[i] % 9 + 1;
    s.input(wrong);
    expect(s.e.mistakes, 1);
    s.actions.firstWhere((a) => a.id == 'erase').onPressed();
    expect(s.e.values[i], 0);
    s.actions.firstWhere((a) => a.id == 'undo').onPressed();
    expect(s.e.values[i], wrong);
    s.actions.firstWhere((a) => a.id == 'hint').onPressed();
    expect(s.e.values[i], s.e.solution[i]);
    s.dispose();
  });

  test('progress is restored for the same difficulty only', () {
    final s = _session();
    s.select(List.generate(81, (i) => i).firstWhere((i) => !s.e.isGiven(i)));
    s.hint();
    final saved = s.saveState()!;
    expect(_session(saved: saved).e.values, s.e.values);
    expect(_session(d: Difficulty.medium, saved: saved).e.hintsUsed, 0);
    s.dispose();
  });

  testWidgets('tapping a square and a digit fills it, both orientations', (
    tester,
  ) async {
    for (final size in const [Size(390, 600), Size(820, 390)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      final s = _session();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Builder(builder: s.buildView)),
        ),
      );
      final i = List.generate(81, (i) => i).firstWhere((i) => !s.e.isGiven(i));
      final grid = tester.getRect(find.bySemanticsLabel('Sudoku grid'));
      final cell = grid.width / 9;
      await tester.tapAt(
        grid.topLeft + Offset((i % 9 + 0.5) * cell, (i ~/ 9 + 0.5) * cell),
      );
      await tester.pump();
      expect(s.selected, i);
      final d = s.e.solution[i];
      await tester.tap(find.bySemanticsLabel(RegExp('^Digit $d,')));
      await tester.pump();
      expect(s.e.values[i], d);
      expect(tester.takeException(), isNull);
      s.dispose();
      await tester.pumpWidget(const SizedBox());
    }
    tester.view.reset();
  });
}
