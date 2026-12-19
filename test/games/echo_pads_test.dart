import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/games/brain/echo_pads/echo_pads_module.dart';
import 'package:offline_games_platform/games/brain/echo_pads/logic/echo_engine.dart';

void main() {
  test('engine: right presses advance, a wrong one ends the run', () {
    final e = EchoEngine(pads: 4, seed: 1)..extend();
    expect(e.press(e.sequence[0]), EchoResult.roundComplete);
    expect(e.completed, 1);
    e.extend();
    expect(e.press(e.sequence[0]), EchoResult.correct);
    expect(e.press((e.sequence[1] + 1) % 4), EchoResult.wrong);
    expect(e.over, isTrue);
    expect(e.press(0), EchoResult.ignored);
    expect(e.completed, 1);
  });

  test('engine: taps beyond the sequence are ignored', () {
    final e = EchoEngine(pads: 6, seed: 2)..extend();
    e.press(e.sequence[0]);
    expect(e.press(0), EchoResult.ignored);
    expect(e.sequence.every((p) => p >= 0 && p < 6), isTrue);
  });

  testWidgets('a session plays back, accepts the echo and grows', (
    tester,
  ) async {
    for (final size in const [Size(390, 700), Size(844, 390)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      final s = EchoPadsSession(
        const GameLaunch(difficulty: Difficulty.hard, hapticsEnabled: false),
        seed: 5,
      );
      final events = <GameEvent>[];
      s.events.listen(events.add);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Builder(builder: s.buildView)),
        ),
      );
      await tester.pump(const Duration(milliseconds: 800));
      expect(s.phase.value, EchoPhase.watch);
      // Taps during playback do nothing.
      s.tapPad(0);
      expect(s.engine.position, 0);
      for (var round = 1; round <= 3; round++) {
        await tester.pump(s.playbackTime + const Duration(milliseconds: 50));
        expect(s.phase.value, EchoPhase.repeat, reason: 'round $round');
        for (final p in [...s.engine.sequence]) {
          await tester.tap(find.bySemanticsLabel(RegExp('^Pad ${p + 1}')));
          await tester.pump(const Duration(milliseconds: 200));
        }
        expect(s.engine.completed, round);
        await tester.pump(const Duration(milliseconds: 700));
      }
      await tester.pump(s.playbackTime + const Duration(milliseconds: 50));
      final wrong = (s.engine.sequence[0] + 1) % 6;
      s.tapPad(wrong);
      await tester.pump();
      final done = events.whereType<GameCompleted>().single;
      expect(done.score, 3);
      expect(tester.takeException(), isNull);
      s.dispose();
      await tester.pumpWidget(const SizedBox());
    }
    tester.view.reset();
  });

  testWidgets('pausing replays the sequence on resume', (tester) async {
    final s = EchoPadsSession(
      const GameLaunch(difficulty: Difficulty.easy, hapticsEnabled: false),
      seed: 1,
    );
    await tester.pump(const Duration(milliseconds: 800));
    s.pause();
    await tester.pump(const Duration(seconds: 3));
    expect(s.phase.value, EchoPhase.watch);
    s.resume();
    await tester.pump(s.playbackTime + const Duration(milliseconds: 50));
    expect(s.phase.value, EchoPhase.repeat);
    s.dispose();
  });
}
