import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/games/arrow/slither_out/slither_out_module.dart';

SlitherOutSession _session({
  Difficulty d = Difficulty.easy,
  Map<String, dynamic>? saved,
}) => SlitherOutSession(
  GameLaunch(difficulty: d, savedState: saved, hapticsEnabled: false),
);

void main() {
  test('difficulty picks the start level', () {
    expect(_session().engine.level.number, 1);
    expect(_session(d: Difficulty.medium).engine.level.number, 41);
    expect(_session(d: Difficulty.hard).engine.level.number, 81);
  });

  test('following hints clears a level and advances on next round', () async {
    final s = _session(d: Difficulty.medium);
    final events = <GameEvent>[];
    s.events.listen(events.add);
    var guard = 0;
    while (!s.engine.isComplete && guard++ < 200) {
      final h = s.engine.hint(countUse: false)!;
      s.tapCell(h.head);
      expect(s.anim.value, isA<EscapeAnim>());
      s.animationDone();
    }
    await Future<void>.delayed(Duration.zero);
    final done = events.whereType<GameCompleted>().single;
    expect(done.won, isTrue);
    expect(done.score, 41);
    expect(done.message, startsWith('★★★'));
    final saved = s.saveState()!;
    expect(saved['next'], {'medium': 42});
    s.nextRound();
    expect(s.engine.level.number, 42);
    expect(
      _session(d: Difficulty.medium, saved: saved).engine.level.number,
      42,
    );
    s.dispose();
  });

  test('partial progress is restored, undo puts a snake back', () {
    final s = _session();
    final first = s.engine.hint(countUse: false)!;
    s.tapCell(first.head);
    s.animationDone();
    final restored = _session(saved: s.saveState());
    expect(restored.engine.state.escapeOrder, [first.id]);
    restored.actions.firstWhere((a) => a.id == 'undo').onPressed();
    expect(restored.engine.state.escapeOrder, isEmpty);
    s.dispose();
    restored.dispose();
  });

  testWidgets('tapping a free snake on screen makes it escape', (tester) async {
    tester.view.physicalSize = const Size(400, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final s = _session();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Builder(builder: s.buildView)),
      ),
    );
    final board = tester.getRect(find.byType(CustomPaint).last);
    final level = s.engine.level;
    final cell = board.width / level.width;
    final target = s.engine.hint(countUse: false)!;
    final before = s.engine.state.activeSnakes.length;
    await tester.tapAt(
      board.topLeft +
          Offset((target.head.x + 0.5) * cell, (target.head.y + 0.5) * cell),
    );
    await tester.pump();
    expect(s.anim.value, isA<EscapeAnim>());
    await tester.pump(const Duration(seconds: 2));
    expect(s.anim.value, isNull);
    expect(s.engine.state.activeSnakes.length, before - 1);
    expect(tester.takeException(), isNull);
    s.dispose();
    await tester.pumpWidget(const SizedBox());
  });
}
