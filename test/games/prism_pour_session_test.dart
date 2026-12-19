import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/games/sorting/prism_pour/prism_pour_module.dart';
import 'package:offline_games_platform/games/sorting/prism_pour/src/game/levels/level_repository.dart';

final _repo = LevelRepository.fromJsonString(
  File('assets/games/prism_pour/levels.json').readAsStringSync(),
);

PrismPourSession _session({
  Difficulty d = Difficulty.easy,
  Map<String, dynamic>? saved,
}) => PrismPourSession(
  GameLaunch(difficulty: d, savedState: saved, hapticsEnabled: false),
  levels: Future.value(_repo),
);

Future<void> _mount(WidgetTester tester, PrismPourSession s) async {
  tester.view.physicalSize = const Size(400, 720);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: Builder(builder: s.buildView)),
    ),
  );
  await tester.pump();
  await tester.pump();
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 200 && (tester.binding.hasScheduledFrame); i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  test('stars follow par', () {
    expect(prismStars(10, 10), 3);
    expect(prismStars(14, 10), 2);
    expect(prismStars(15, 10), 1);
  });

  testWidgets('difficulty picks the tier start', (tester) async {
    final hard = _session(d: Difficulty.hard);
    await _mount(tester, hard);
    expect(hard.level.difficulty.name, 'expert');
    hard.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('playing the stored solution wins and unlocks the next level', (
    tester,
  ) async {
    final s = _session();
    final events = <GameEvent>[];
    s.events.listen(events.add);
    await _mount(tester, s);
    expect(s.level.id, 1);
    for (final m in s.level.solution) {
      s.board!.tapBottle(m.from);
      s.board!.tapBottle(m.to);
      await _settle(tester);
    }
    await tester.pump(const Duration(seconds: 2));
    final done = events.whereType<GameCompleted>().single;
    expect(done.won, isTrue);
    expect(done.title, 'Level 1 cleared');
    expect(done.message, startsWith('★★★'));
    expect(s.saveState()!['next'], {'easy': 2});
    s.nextRound();
    await tester.pump();
    await tester.pump();
    expect(s.level.id, 2);
    expect(s.board, isNotNull);
    s.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a move in progress is saved and restored; undo works', (
    tester,
  ) async {
    final s = _session();
    await _mount(tester, s);
    final m = s.level.solution.first;
    s.board!.tapBottle(m.from);
    s.board!.tapBottle(m.to);
    await _settle(tester);
    expect(s.play.value!.moves, 1);
    final saved = s.saveState();
    expect(saved!['current'], isNotNull);
    s.dispose();
    await tester.pumpWidget(const SizedBox());

    final again = _session(saved: saved);
    await _mount(tester, again);
    expect(again.play.value!.moves, 1);
    expect(again.actions.first.enabled.value, isTrue);
    again.actions.first.onPressed();
    await _settle(tester);
    expect(again.play.value!.moves, 0);
    expect(tester.takeException(), isNull);
    again.dispose();
    await tester.pumpWidget(const SizedBox());
  });
}
