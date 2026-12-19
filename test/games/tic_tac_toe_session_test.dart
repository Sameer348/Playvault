import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/games/board/tic_tac_toe/tic_tac_toe_module.dart';

TicTacToeSession _session({
  bool ai = true,
  int variant = 0,
  Difficulty d = Difficulty.hard,
  Map<String, dynamic>? saved,
}) => TicTacToeSession(
  GameLaunch(
    difficulty: d,
    variant: variant,
    playerCount: 2,
    vsComputer: ai,
    savedState: saved,
    hapticsEnabled: false,
  ),
  seed: 1,
);

void main() {
  testWidgets('the computer answers, undo takes back both moves', (
    tester,
  ) async {
    final s = _session();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Builder(builder: s.buildView)),
      ),
    );
    await tester.tap(find.bySemanticsLabel('Row 1, column 1, empty'));
    await tester.pump();
    expect(s.p.filled, 1);
    expect(s.canHumanMove, isFalse);
    await tester.pump(const Duration(milliseconds: 500));
    expect(s.p.filled, 2);
    expect(s.canHumanMove, isTrue);
    s.undo();
    expect(s.p.filled, 0);
    s.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  test(
    'pass and play: X wins, a win is not counted against a computer',
    () async {
      final s = _session(ai: false);
      final events = <GameEvent>[];
      s.events.listen(events.add);
      for (final i in [0, 3, 1, 4, 2]) {
        s.tapCell(i);
      }
      await Future<void>.delayed(Duration.zero);
      final done = events.whereType<GameCompleted>().single;
      expect(done.title, 'X wins!');
      expect(events.whereType<ScoreUpdated>(), isEmpty);
      s.dispose();
    },
  );

  test('beating the easy computer counts a win and is saved', () async {
    // Find a seed-independent win: keep playing the first free cell and
    // retry new games until the human wins once.
    final s = _session(d: Difficulty.easy);
    final events = <GameEvent>[];
    s.events.listen(events.add);
    for (var game = 0; game < 60; game++) {
      while (!s.p.isOver) {
        if (s.canHumanMove) {
          // Take a win if there is one, otherwise the centre or first free.
          final free = s.p.freeCells;
          final win = free.where((i) {
            final t = s.p.copy()..cells[i] = 0;
            return t.winner == 0;
          });
          s.tapCell(
            win.isNotEmpty ? win.first : (free.contains(4) ? 4 : free.first),
          );
        }
        await Future<void>.delayed(const Duration(milliseconds: 450));
      }
      if (events.whereType<ScoreUpdated>().isNotEmpty) break;
      s.restart();
    }
    expect(events.whereType<ScoreUpdated>().first.score, 1);
    expect(s.saveState()!['wins'], greaterThanOrEqualTo(1));
    s.dispose();
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('a saved game resumes, but not on another board size', () {
    final s = _session(ai: false)..tapCell(4);
    final saved = s.saveState();
    // The details screen offers "Continue" only for this exact format.
    expect((saved!['current'] as Map)['setup'], s.launch.setupKey);
    expect(_session(ai: false, saved: saved).p.filled, 1);
    expect(_session(ai: false, variant: 1, saved: saved).p.n, 4);
    expect(_session(ai: false, variant: 1, saved: saved).p.filled, 0);
  });
}
