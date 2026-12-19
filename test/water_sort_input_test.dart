import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/games/sorting/water_sort/water_sort_module.dart';

void main() {
  testWidgets('tap a tube then an empty tube pours, and survives rotation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final s = WaterSortSession(
      const GameLaunch(difficulty: Difficulty.easy, hapticsEnabled: false),
    );
    addTearDown(s.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Builder(builder: s.buildView)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));

    final rects = s.game.tubeRects;
    final empty = s.logic.tubes.indexWhere((t) => t.isEmpty);
    await tester.tapAt(rects[0].center);
    await tester.pump(const Duration(milliseconds: 16));
    expect(s.game.selectedTube, 0);

    await tester.tapAt(rects[empty].center);
    await tester.pump(const Duration(milliseconds: 16));
    expect(s.logic.moves, 1);
    expect(s.logic.tubes[empty], isNotEmpty);
    // Let the pour animation finish.
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(s.game.isAnimating, isFalse);

    // Rotate: layout changes, puzzle state does not.
    final before = s.logic.tubes.map((t) => [...t]).toList();
    tester.view.physicalSize = const Size(800, 400);
    await tester.pump(const Duration(milliseconds: 50));
    expect(s.game.tubeRects.first, isNot(rects.first));
    expect(s.logic.tubes, before);
    expect(s.logic.moves, 1);
  });
}
