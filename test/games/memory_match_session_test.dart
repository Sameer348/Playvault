import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/games/brain/memory_match/memory_match_module.dart';

MemoryMatchSession _session({
  Difficulty d = Difficulty.medium,
  Map<String, dynamic>? saved,
}) => MemoryMatchSession(
  GameLaunch(difficulty: d, savedState: saved, hapticsEnabled: false),
  seed: 6,
);

int _partner(MemoryMatchSession s, int i) => [
  for (var j = 0; j < s.e.faces.length; j++)
    if (j != i && s.e.faces[j] == s.e.faces[i]) j,
].single;

void main() {
  test('difficulty sets the number of pairs', () {
    expect(_session(d: Difficulty.easy).e.pairs, 6);
    expect(_session().e.pairs, 8);
    expect(_session(d: Difficulty.hard).e.pairs, 12);
  });

  test('a perfect game finishes with three stars and moves as score', () async {
    final s = _session();
    final events = <GameEvent>[];
    s.events.listen(events.add);
    for (var i = 0; i < s.e.faces.length; i++) {
      if (s.e.matched[i]) continue;
      s.tapCard(i);
      s.tapCard(_partner(s, i));
    }
    await Future<void>.delayed(Duration.zero);
    final done = events.whereType<GameCompleted>().single;
    expect(done.score, 8);
    expect(done.message, startsWith('★★★'));
    s.dispose();
  });

  test('a wrong pair flips back after a moment; progress restores', () async {
    final s = _session();
    final other = List.generate(
      16,
      (i) => i,
    ).firstWhere((i) => i != 0 && s.e.faces[i] != s.e.faces[0]);
    s.tapCard(0);
    s.tapCard(other);
    expect(s.e.isFaceUp(0), isTrue);
    await Future<void>.delayed(
      MemoryMatchSession.reveal + const Duration(milliseconds: 50),
    );
    expect(s.e.isFaceUp(0), isFalse);
    s.tapCard(0);
    s.tapCard(_partner(s, 0));
    final again = _session(saved: s.saveState());
    expect(again.e.matchedPairs, 1);
    expect(again.e.moves, 2);
    s.dispose();
  });

  testWidgets('cards flip when tapped, in both orientations', (tester) async {
    for (final size in const [Size(390, 640), Size(820, 390)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      final s = _session(d: Difficulty.hard);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Builder(builder: s.buildView)),
        ),
      );
      await tester.tap(find.bySemanticsLabel('Card 1, face down'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(s.e.isFaceUp(0), isTrue);
      expect(find.bySemanticsLabel(RegExp(r'^Card 1, [A-Z]')), findsOneWidget);
      expect(tester.takeException(), isNull);
      s.dispose();
      await tester.pumpWidget(const SizedBox());
    }
    tester.view.reset();
  });
}
