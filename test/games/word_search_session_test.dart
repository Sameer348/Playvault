import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/games/word/word_search/word_search_module.dart';

WordSearchSession _session({
  Difficulty d = Difficulty.medium,
  Map<String, dynamic>? saved,
}) => WordSearchSession(
  GameLaunch(difficulty: d, savedState: saved, hapticsEnabled: false),
  seed: 11,
);

void main() {
  testWidgets('dragging across a word finds it, in both orientations', (
    tester,
  ) async {
    for (final size in const [Size(390, 720), Size(844, 390)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      final s = _session(d: Difficulty.hard);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Builder(builder: s.buildView)),
        ),
      );
      final g = s.g;
      final cells = g.cellsOf(g.words.first);
      Offset centreOf(int i) => tester.getCenter(
        find.bySemanticsLabel(
          '${g.grid[i]}, row ${i ~/ g.cols + 1}, column ${i % g.cols + 1}',
        ),
      );
      final from = centreOf(cells.first), to = centreOf(cells.last);
      final gesture = await tester.startGesture(from);
      await gesture.moveTo(Offset.lerp(from, to, 0.5)!);
      await gesture.moveTo(to);
      await gesture.up();
      await tester.pump();
      expect(g.found, [0]);
      expect(
        find.bySemanticsLabel('${g.words.first.word}, found'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      s.dispose();
      await tester.pumpWidget(const SizedBox());
    }
    tester.view.reset();
  });

  test('tap first and last letters; finishing reports the time', () async {
    final s = _session(d: Difficulty.easy);
    final events = <GameEvent>[];
    s.events.listen(events.add);
    for (final w in [...s.g.words]) {
      final c = s.g.cellsOf(w);
      s.tapCell(c.first);
      s.tapCell(c.last);
    }
    await Future<void>.delayed(Duration.zero);
    final done = events.whereType<GameCompleted>().single;
    expect(done.title, 'All words found!');
    expect(s.saveState()!.containsKey('current'), isFalse);
    s.dispose();
  });

  test('hint costs time; progress resumes', () {
    final s = _session();
    final c = s.g.cellsOf(s.g.words[1]);
    s.tapCell(c.last);
    s.tapCell(c.first);
    s.hint();
    expect(s.hinted, s.g.words[0].start);
    expect(s.seconds, greaterThanOrEqualTo(15));
    final again = _session(saved: s.saveState());
    expect(again.g.found, [1]);
    expect(again.seconds, greaterThanOrEqualTo(15));
    s.dispose();
    again.dispose();
  });
}
