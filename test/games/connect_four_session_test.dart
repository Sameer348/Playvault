import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/games/board/connect_four/connect_four_module.dart';

ConnectFourSession _session({
  bool ai = true,
  Difficulty d = Difficulty.medium,
  Map<String, dynamic>? saved,
}) => ConnectFourSession(
  GameLaunch(
    difficulty: d,
    playerCount: 2,
    vsComputer: ai,
    savedState: saved,
    hapticsEnabled: false,
  ),
  seed: 4,
);

void main() {
  testWidgets('tapping a column drops a disc; the computer replies', (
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
      await tester.tap(find.bySemanticsLabel('Column 4'));
      await tester.pump();
      expect(s.p.at(5, 3), 0);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 600));
      expect(s.p.filled, 2);
      expect(tester.takeException(), isNull);
      s.dispose();
      await tester.pumpWidget(const SizedBox());
    }
    tester.view.reset();
  });

  test('pass and play: four down wins for Green', () async {
    final s = _session(ai: false);
    final events = <GameEvent>[];
    s.events.listen(events.add);
    for (final c in [0, 1, 0, 1, 0, 1, 0]) {
      s.tapColumn(c);
    }
    await Future<void>.delayed(Duration.zero);
    expect(events.whereType<GameCompleted>().single.title, 'Green wins!');
    s.dispose();
  });

  test('undo, then a saved game resumes on the same setup only', () {
    final s = _session(ai: false)
      ..tapColumn(3)
      ..tapColumn(3)
      ..undo();
    expect(s.p.filled, 1);
    final saved = s.saveState();
    expect(_session(ai: false, saved: saved).p.filled, 1);
    expect(_session(ai: true, saved: saved).p.filled, 0);
    s.dispose();
  });
}
