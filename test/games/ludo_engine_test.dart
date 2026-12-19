import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/board/ludo/logic/ludo_engine.dart';

LudoEngine _engine({
  int players = 2,
  LudoVariant v = LudoVariant.classic,
  int seed = 1,
}) => LudoEngine(
  players: [
    for (final c in colorsFor(players))
      LudoPlayer(color: c, isAi: false, name: c.name),
  ],
  variant: v,
  random: Random(seed),
);

void main() {
  test('track geometry: start offsets and safe squares', () {
    expect(absoluteSquare(LudoColor.red, 0), 0);
    expect(absoluteSquare(LudoColor.green, 0), 13);
    expect(absoluteSquare(LudoColor.blue, 50), (39 + 50) % 52);
    expect(absoluteSquare(LudoColor.red, 51), isNull); // home column
    expect(absoluteSquare(LudoColor.red, -1), isNull);
    for (final c in LudoColor.values) {
      expect(kSafeSquares.contains(absoluteSquare(c, 0)), isTrue);
    }
  });

  test('a token needs a 6 to leave the yard', () {
    final e = _engine();
    final r = e.roll(3);
    expect(r.passed, isTrue);
    expect(e.current, 1);
    e.roll(6);
    expect(e.movable, [0, 1, 2, 3]);
    final m = e.move(2);
    expect(m.to, 0);
    expect(m.extraTurn, isTrue);
    expect(e.current, 1);
  });

  test('capture sends the victim home and grants another roll', () {
    final e = _engine();
    // Red token on progress 3 (abs 3). Yellow (offset 26) token at abs 1.
    e.players[0].tokens[0] = 3;
    e.players[1].tokens[0] = (1 - 26) % 52; // progress 27 → abs 1
    expect(absoluteSquare(LudoColor.yellow, e.players[1].tokens[0]), 1);
    e.current = 1;
    e.roll(2);
    final m = e.move(0);
    expect(m.captures.single.player, 0);
    expect(e.players[0].tokens[0], -1);
    expect(m.extraTurn, isTrue);
    expect(e.current, 1);
  });

  test('tokens on safe squares cannot be captured', () {
    final e = _engine();
    e.players[0].tokens[0] = 8; // abs 8: star square
    e.players[1].tokens[0] = (5 - 26) % 52; // abs 5
    e.current = 1;
    e.roll(3);
    final m = e.move(0);
    expect(m.captures, isEmpty);
    expect(e.players[0].tokens[0], 8);
    expect(m.extraTurn, isFalse);
  });

  test('home needs an exact roll and gives an extra turn', () {
    final e = _engine();
    e.players[0].tokens[0] = 53;
    e.roll(5); // 58 > 56: no move; other tokens in yard
    expect(e.current, 1);
    e.current = 0;
    e.roll(3);
    final m = e.move(0);
    expect(m.to, kHome);
    expect(m.extraTurn, isTrue);
  });

  test('third six in a row forfeits the turn', () {
    final e = _engine();
    e.roll(6);
    e.move(0);
    e.roll(6);
    e.move(0);
    final r = e.roll(6);
    expect(r.forfeited, isTrue);
    expect(e.current, 1);
    expect(e.players[0].tokens[0], 6);
  });

  test('quick variant ends when the first token gets home', () {
    final e = _engine(v: LudoVariant.quick);
    e.players[0].tokens[1] = 52;
    e.roll(4);
    final m = e.move(1);
    expect(m.won, isTrue);
    expect(e.isOver, isTrue);
    expect(e.winner, 0);
  });

  for (final players in [2, 3, 4]) {
    test('$players computer players always finish a classic game', () {
      final e = _engine(players: players, seed: players);
      final ai = LudoAi(random: Random(players));
      var guard = 0;
      while (!e.isOver && guard++ < 20000) {
        e.roll();
        if (e.phase == LudoPhase.awaitingMove) {
          e.move(ai.choose(e, (e.current % 3)));
        }
        // Invariant: no two colours share a non-safe square.
        final seen = <int, LudoColor>{};
        for (final p in e.players) {
          for (final t in p.tokens) {
            final a = absoluteSquare(p.color, t);
            if (a == null || kSafeSquares.contains(a)) continue;
            expect(seen[a] == null || seen[a] == p.color, isTrue);
            seen[a] = p.color;
          }
        }
      }
      expect(e.isOver, isTrue);
      expect(e.players[e.winner!].homeCount, kTokensPerPlayer);
    });
  }

  test('save and restore round trip', () {
    final e = _engine(players: 4);
    e.roll(6);
    final j = e.toJson();
    final r = LudoEngine.fromJson(j)!;
    expect(r.phase, LudoPhase.awaitingMove);
    expect(r.movable, e.movable);
    expect(r.players.length, 4);
    expect(LudoEngine.fromJson({'v': 2}), isNull);
  });

  test('hard AI prefers a capture', () {
    final e = _engine();
    e.players[0].tokens[0] = 10; // can capture at abs 14 with a 4
    e.players[0].tokens[1] = 30;
    e.players[1].tokens[0] = (14 - 26) % 52;
    e.roll(4);
    expect(LudoAi(random: Random(1)).choose(e, 2), 0);
  });
}
