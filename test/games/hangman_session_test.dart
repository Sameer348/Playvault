import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/games/word/hangman/hangman_module.dart';
import 'package:offline_games_platform/games/word/hangman/logic/hangman_engine.dart';

HangmanSession _session({
  Difficulty d = Difficulty.medium,
  Map<String, dynamic>? saved,
}) => HangmanSession(
  GameLaunch(difficulty: d, savedState: saved, hapticsEnabled: false),
  seed: 3,
);

void main() {
  testWidgets('tapping keys guesses letters in both orientations', (
    tester,
  ) async {
    for (final size in const [
      Size(320, 640),
      Size(390, 760),
      Size(844, 390),
      Size(667, 375),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      final s = _session();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Builder(builder: s.buildView)),
        ),
      );
      final inWord = s.g.word[0];
      await tester.tap(find.bySemanticsLabel(inWord));
      await tester.pump(const Duration(milliseconds: 400));
      expect(s.g.guessed, contains(inWord));
      expect(find.bySemanticsLabel('$inWord, in the word'), findsOneWidget);
      expect(tester.takeException(), isNull);
      s.dispose();
      await tester.pumpWidget(const SizedBox());
    }
    tester.view.reset();
  });

  test('winning builds a streak; losing resets it', () async {
    final s = _session();
    final events = <GameEvent>[];
    s.events.listen(events.add);
    for (final l in s.g.word.split('').toSet()) {
      s.guess(l);
    }
    await Future<void>.delayed(Duration.zero);
    final win = events.whereType<GameCompleted>().single;
    expect(win.won, isTrue);
    expect(win.canContinue, isTrue);
    expect(s.streak, 1);
    final first = s.g.word;
    s.nextRound();
    expect(s.g.word, isNot(first));
    expect(s.streak, 1);
    s.game = Hangman('SUN', 'Space', 2);
    s
      ..guess('X')
      ..guess('Y');
    expect(s.streak, 0);
    s.dispose();
  });

  test('a word in progress and the streak survive a reload', () {
    final s = _session();
    s.guess(s.g.word[0]);
    final again = _session(saved: s.saveState());
    expect(again.g.word, s.g.word);
    expect(again.g.guessed, s.g.guessed);
    s.dispose();
    again.dispose();
  });
}
