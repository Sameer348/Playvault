import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/games/board/reversi/reversi_module.dart';

ReversiSession _session({bool ai = true, Map<String, dynamic>? saved}) =>
    ReversiSession(
      GameLaunch(
        difficulty: Difficulty.medium,
        playerCount: 2,
        vsComputer: ai,
        savedState: saved,
        hapticsEnabled: false,
      ),
      seed: 2,
    );

void main() {
  testWidgets('legal moves are offered; the computer replies', (tester) async {
    for (final size in const [Size(390, 700), Size(844, 390)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      final s = _session();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Builder(builder: s.buildView)),
        ),
      );
      expect(find.bySemanticsLabel(RegExp('legal move')), findsNWidgets(4));
      await tester.tap(find.bySemanticsLabel('Row 3, column 4, legal move'));
      await tester.pump();
      expect(s.p.count(0), 4);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 400));
      expect(s.p.turn, 0);
      expect(s.p.count(0) + s.p.count(1), 6);
      expect(tester.takeException(), isNull);
      s.dispose();
      await tester.pumpWidget(const SizedBox());
    }
    tester.view.reset();
  });

  test('illegal taps are ignored; HUD shows the count', () {
    final s = _session(ai: false)..tapCell(0);
    expect(s.p.count(0), 2);
    s.tapCell(19);
    expect(s.hud.value.detail, 'Dark 4  ·  Light 1');
    s.dispose();
  });

  test('pass and play finishes and reports the winner', () async {
    final s = _session(ai: false);
    final events = <GameEvent>[];
    s.events.listen(events.add);
    while (!s.p.isOver) {
      s.tapCell(s.p.legalMoves().first);
    }
    await Future<void>.delayed(Duration.zero);
    final done = events.whereType<GameCompleted>().single;
    expect(done.message, startsWith('Final count'));
    expect(s.saveState()!.containsKey('current'), isFalse);
    s.dispose();
  });
}
