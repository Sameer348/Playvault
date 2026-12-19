import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/games/board/snakes_ladders/logic/game_state.dart';
import 'package:offline_games_platform/games/board/snakes_ladders/snakes_ladders_module.dart';

SnakesLaddersSession _session({
  int players = 2,
  bool ai = false,
  int variant = 0,
  Map<String, dynamic>? saved,
}) => SnakesLaddersSession(
  GameLaunch(
    difficulty: Difficulty.medium,
    playerCount: players,
    vsComputer: ai,
    variant: variant,
    savedState: saved,
    hapticsEnabled: false,
  ),
);

/// Plays every seat as a human until somebody wins.
void _playOut(SnakesLaddersSession s) {
  for (var guard = 0; guard < 5000 && !s.e.state.isOver; guard++) {
    if (s.canDecide) {
      s.decide(false);
    } else {
      s.roll();
    }
    final r = s.lastTurn.value!;
    if (!r.needsDecision) s.turnAnimated(r);
  }
}

void main() {
  test('setup creates the requested seats', () {
    final s = _session(players: 4, ai: true);
    expect(s.e.state.players, hasLength(4));
    expect(s.e.state.players.first.spec.isAi, isFalse);
    expect(s.e.state.players.skip(1).every((p) => p.spec.isAi), isTrue);
    expect(_session(variant: 1).e.rules.isAction, isTrue);
  });

  for (final variant in [0, 1]) {
    test('pass-and-play game runs to a winner (variant $variant)', () async {
      final s = _session(players: 3, variant: variant);
      final events = <GameEvent>[];
      s.events.listen(events.add);
      _playOut(s);
      await Future<void>.delayed(Duration.zero);
      expect(s.e.state.isOver, isTrue);
      expect(s.e.state.players[s.e.state.winner!].position, 100);
      expect(events.whereType<GameCompleted>(), hasLength(1));
      // A finished game is not offered as "Continue".
      expect(s.saveState()!.containsKey('current'), isFalse);
      s.dispose();
    });
  }

  test('a game in progress resumes only with the same setup', () {
    final s = _session(players: 3);
    s.roll();
    s.turnAnimated(s.lastTurn.value!);
    final saved = s.saveState()!;
    final again = _session(players: 3, saved: saved);
    expect(again.e.state.turn, s.e.state.turn);
    expect(
      again.e.state.players.map((p) => p.position),
      s.e.state.players.map((p) => p.position),
    );
    final other = _session(players: 2, saved: saved);
    expect(other.e.state.turn, 1);
  });

  testWidgets('roll button moves the current token', (tester) async {
    tester.view.physicalSize = const Size(420, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final s = _session();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Builder(builder: s.buildView)),
      ),
    );
    await tester.pump();
    expect(s.e.state.turn, 1);
    await tester.tap(find.text('Roll'));
    await tester.pump();
    expect(s.animating, isTrue);
    // Dice, hops and a possible ladder or snake: step frames like a device.
    for (var i = 0; i < 300 && s.animating; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(s.animating, isFalse);
    expect(s.e.state.players.first.position, greaterThan(0));
    expect(s.e.state.phase, TurnPhase.awaitingRoll);
    s.dispose();
  });
}
