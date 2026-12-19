import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/games/puzzle/game_2048/game_2048_module.dart';
import 'package:offline_games_platform/games/puzzle/game_2048/logic/game_2048_engine.dart';

Game2048Session _session({int variant = 0, Map<String, dynamic>? saved}) =>
    Game2048Session(
      GameLaunch(
        difficulty: Difficulty.medium,
        variant: variant,
        savedState: saved,
        hapticsEnabled: false,
      ),
      seed: 5,
    );

/// Plays until a move succeeds, trying directions in a fixed order.
bool _anyMove(Game2048Session s) => SlideDir.values.any((d) => s.slide(d));

void main() {
  test('board size follows the variant', () {
    expect(_session().e.size, 4);
    expect(_session(variant: 1).e.size, 5);
    expect(_session(variant: 2).e.size, 3);
    expect(_session(variant: 2).e.target, 256);
  });

  test('a game played to the end reports the score once', () async {
    final s = _session(variant: 2);
    final events = <GameEvent>[];
    s.events.listen(events.add);
    for (var i = 0; i < 5000 && _anyMove(s); i++) {}
    await Future<void>.delayed(Duration.zero);
    final done = events.whereType<GameCompleted>().where(
      (c) => c.title == 'No moves left',
    );
    expect(done, hasLength(1));
    expect(done.single.score, s.e.score);
    expect(s.saveState()!.containsKey('current'), isFalse);
    expect(s.actions.single.enabled.value, isFalse);
  });

  test('progress is saved per board size', () {
    final s = _session();
    _anyMove(s);
    final saved = s.saveState()!;
    final again = _session(saved: saved);
    expect(again.e.score, s.e.score);
    expect(again.e.tiles.length, s.e.tiles.length);
    expect(_session(variant: 1, saved: saved).e.size, 5);
  });

  testWidgets('swipes and arrow keys move tiles', (tester) async {
    for (final size in const [Size(390, 640), Size(820, 390)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      final s = _session();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Builder(builder: s.buildView)),
        ),
      );
      final center = tester.getCenter(find.byType(GestureDetector).first);
      for (final o in const [
        Offset(-120, 0),
        Offset(0, -120),
        Offset(120, 0),
        Offset(0, 120),
      ]) {
        await tester.dragFrom(center, o);
        await tester.pump(const Duration(milliseconds: 300));
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump(const Duration(milliseconds: 300));
      expect(s.e.moves, greaterThan(0));
      expect(tester.takeException(), isNull);
      s.dispose();
      await tester.pumpWidget(const SizedBox());
    }
    tester.view.reset();
  });
}
