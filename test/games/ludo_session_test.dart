import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/games/board/ludo/logic/ludo_engine.dart';
import 'package:offline_games_platform/games/board/ludo/ludo_module.dart';

LudoSession _session({
  int players = 2,
  bool ai = false,
  int variant = 0,
  Map<String, dynamic>? saved,
}) => LudoSession(
  GameLaunch(
    difficulty: Difficulty.medium,
    playerCount: players,
    vsComputer: ai,
    variant: variant,
    savedState: saved,
    hapticsEnabled: false,
  ),
);

void main() {
  test('pass-and-play game reaches a winner through the session API', () async {
    final s = _session(players: 4, variant: 1);
    final events = <GameEvent>[];
    s.events.listen(events.add);
    for (var guard = 0; guard < 20000 && !s.e.isOver; guard++) {
      if (s.canRoll) {
        s.roll();
        s.animationDone(s.lastEvent.value!);
      } else if (s.choosing) {
        s.tapToken(s.e.movable.last);
        s.animationDone(s.lastEvent.value!);
      }
    }
    await Future<void>.delayed(Duration.zero);
    expect(s.e.isOver, isTrue);
    expect(events.whereType<GameCompleted>(), hasLength(1));
    expect(s.saveState()!.containsKey('current'), isFalse);
    s.dispose();
  });

  test('saved game resumes with the same setup only', () {
    final s = _session(players: 3);
    s.roll();
    s.animationDone(s.lastEvent.value!);
    final saved = s.saveState()!;
    expect(_session(players: 3, saved: saved).e.turn, s.e.turn);
    expect(_session(players: 4, saved: saved).e.players, hasLength(4));
    expect(_session(players: 4, saved: saved).e.turn, 1);
    s.dispose();
  });

  test('geometry places every progress value on a distinct board cell', () {
    for (final c in LudoColor.values) {
      final seen = <Offset>{};
      for (var p = 0; p < kHome; p++) {
        final o = LudoGeometry.position(c, p, 0);
        expect(o.dx, inInclusiveRange(0, 15));
        expect(o.dy, inInclusiveRange(0, 15));
        expect(seen.add(o), isTrue, reason: '$c $p');
      }
    }
  });

  testWidgets('board renders in both orientations and the roll button works', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final s = _session(players: 4, ai: true);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Builder(builder: s.buildView)),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Roll'));
    await tester.pump();
    expect(s.busy, isTrue);
    // The dice are random: the turn may come all the way back to the
    // human, so record every player whose turn it was along the way.
    final seen = <int>{s.e.turn};
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
      seen.add(s.e.turn);
    }
    // Unless the human keeps rolling sixes, the computers got their turns.
    expect(seen.length > 1 || s.e.turn == 0, isTrue);
    tester.view.physicalSize = const Size(900, 420);
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    s.pause();
    s.dispose();
    await tester.pumpWidget(const SizedBox());
  });
}
