import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/games/board/checkers/checkers_module.dart';

CheckersSession _session({bool ai = true, Map<String, dynamic>? saved}) =>
    CheckersSession(
      GameLaunch(
        difficulty: Difficulty.medium,
        playerCount: 2,
        vsComputer: ai,
        savedState: saved,
        hapticsEnabled: false,
      ),
      seed: 9,
    );

int sq(int r, int c) => r * 8 + c;

void main() {
  testWidgets('pick a piece, tap a square; the computer replies', (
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
      await tester.tap(find.bySemanticsLabel('Row 6, column 3, Red piece'));
      await tester.pump();
      expect(s.picked, [sq(5, 2)]);
      expect(find.bySemanticsLabel(RegExp('move here')), findsNWidgets(2));
      await tester.tap(find.bySemanticsLabel('Row 5, column 4, move here'));
      await tester.pump();
      expect(s.p.cells[sq(4, 3)], 0);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(s.p.turn, 0);
      expect(tester.takeException(), isNull);
      s.dispose();
      await tester.pumpWidget(const SizedBox());
    }
    tester.view.reset();
  });

  test('a forced capture is announced; double jumps take two taps', () async {
    final s = _session(ai: false);
    final events = <GameEvent>[];
    s.events.listen(events.add);
    final g = s.p;
    for (var i = 0; i < 64; i++) {
      g.cells[i] = -1;
    }
    g.cells[sq(5, 2)] = 0;
    g.cells[sq(4, 3)] = 1;
    g.cells[sq(2, 5)] = 1;
    g.cells[sq(6, 7)] = 0;
    g.cells[sq(0, 1)] = 1;
    s.tapSquare(sq(6, 7));
    await Future<void>.delayed(Duration.zero);
    expect(events.whereType<GameNotice>(), isNotEmpty);
    s.tapSquare(sq(5, 2));
    expect(s.targets, {sq(3, 4)});
    s.tapSquare(sq(3, 4));
    expect(s.p.turn, 0, reason: 'jump not finished yet');
    s.tapSquare(sq(1, 6));
    expect(s.p.turn, 1);
    expect(s.p.count(1), 1);
    s.dispose();
  });

  test('undo and resume', () {
    final s = _session(ai: false)
      ..tapSquare(sq(5, 2))
      ..tapSquare(sq(4, 3));
    expect(s.p.turn, 1);
    final saved = s.saveState();
    expect(_session(ai: false, saved: saved).p.cells[sq(4, 3)], 0);
    s.undo();
    expect(s.p.cells[sq(5, 2)], 0);
    s.dispose();
  });
}
