import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/games/board/mancala/mancala_module.dart';

MancalaSession _session({bool ai = true, Map<String, dynamic>? saved}) =>
    MancalaSession(
      GameLaunch(
        difficulty: Difficulty.hard,
        playerCount: 2,
        vsComputer: ai,
        savedState: saved,
        hapticsEnabled: false,
      ),
      seed: 1,
    );

void main() {
  testWidgets('tapping a pit sows it; the computer answers', (tester) async {
    for (final size in const [Size(390, 700), Size(844, 390)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      final s = _session();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Builder(builder: s.buildView)),
        ),
      );
      // Pit 1 (4 seeds) ends in pit 5: the turn passes to the computer.
      await tester.tap(find.bySemanticsLabel('South pit 1, 4 seeds'));
      await tester.pump();
      expect(s.p.pits[0], 0);
      for (var i = 0; i < 10 && s.p.turn == 1; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(s.p.turn, 0);
      expect(tester.takeException(), isNull);
      s.dispose();
      await tester.pumpWidget(const SizedBox());
    }
    tester.view.reset();
  });

  test('landing in the store announces another turn', () async {
    final s = _session(ai: false);
    final events = <GameEvent>[];
    s.events.listen(events.add);
    s.tapPit(2);
    await Future<void>.delayed(Duration.zero);
    expect(events.whereType<GameNotice>().single.text, contains('again'));
    expect(s.p.turn, 0);
    s.dispose();
  });

  test('pass and play ends with a result; progress resumes', () async {
    final s = _session(ai: false);
    final events = <GameEvent>[];
    s.events.listen(events.add);
    s.tapPit(0);
    final again = _session(ai: false, saved: s.saveState());
    expect(again.p.pits, s.p.pits);
    while (!s.p.isOver) {
      s.tapPit(s.p.legalMoves().first);
    }
    await Future<void>.delayed(Duration.zero);
    expect(events.whereType<GameCompleted>().single.message, contains('seeds'));
    s.dispose();
    again.dispose();
  });
}
