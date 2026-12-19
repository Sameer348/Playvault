import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/board/snakes_ladders/logic/ai_engine.dart';
import 'package:offline_games_platform/games/board/snakes_ladders/logic/board_engine.dart';
import 'package:offline_games_platform/games/board/snakes_ladders/logic/dice_engine.dart';
import 'package:offline_games_platform/games/board/snakes_ladders/logic/game_engine.dart';
import 'package:offline_games_platform/games/board/snakes_ladders/logic/board_cell.dart';
import 'package:offline_games_platform/games/board/snakes_ladders/logic/game_settings.dart';
import 'package:offline_games_platform/games/board/snakes_ladders/logic/game_state.dart';
import 'package:offline_games_platform/games/board/snakes_ladders/logic/player.dart';

const twoPlayers = [
  PlayerSpec(name: 'A', color: TokenColor.red),
  PlayerSpec(name: 'B', color: TokenColor.blue),
];

GameEngine engine({
  GameRules rules = const GameRules(),
  List<PlayerSpec> players = twoPlayers,
  List<int>? dice,
}) => GameEngine(
  players: players,
  rules: rules,
  dice: dice == null ? null : ScriptedDice(dice),
);

void main() {
  group('dice', () {
    test('secure dice stays within 1..6 and hits every face', () {
      final d = SecureDice();
      final seen = <int>{};
      for (var i = 0; i < 3000; i++) {
        final v = d.roll();
        expect(v, inInclusiveRange(1, 6));
        seen.add(v);
      }
      expect(seen, {1, 2, 3, 4, 5, 6});
    });

    test('seeded dice is roughly uniform', () {
      final d = SecureDice(Random(7));
      final counts = List.filled(7, 0);
      for (var i = 0; i < 60000; i++) {
        counts[d.roll()]++;
      }
      for (var f = 1; f <= 6; f++) {
        expect(counts[f], inInclusiveRange(9000, 11000));
      }
    });

    test('scripted dice replays values and rejects bad ones', () {
      final d = ScriptedDice([2, 5]);
      expect([d.roll(), d.roll(), d.roll()], [2, 5, 2]);
      expect(() => ScriptedDice([7]).roll(), throwsArgumentError);
    });
  });

  group('board numbering', () {
    test('corners and zigzag rows', () {
      expect(BoardGeometry.rowCol(1), (9, 0));
      expect(BoardGeometry.rowCol(10), (9, 9));
      expect(BoardGeometry.rowCol(11), (8, 9));
      expect(BoardGeometry.rowCol(20), (8, 0));
      expect(BoardGeometry.rowCol(21), (7, 0));
      expect(BoardGeometry.rowCol(91), (0, 9));
      expect(BoardGeometry.rowCol(100), (0, 0));
    });

    test('every cell maps to a unique square and back', () {
      final seen = <(int, int)>{};
      for (var c = 1; c <= 100; c++) {
        final rc = BoardGeometry.rowCol(c);
        expect(seen.add(rc), isTrue, reason: 'cell $c duplicates $rc');
        expect(BoardGeometry.cellAt(rc.$1, rc.$2), c);
      }
      expect(seen.length, 100);
    });

    test('consecutive cells are always adjacent squares', () {
      for (var c = 1; c < 100; c++) {
        final a = BoardGeometry.rowCol(c), b = BoardGeometry.rowCol(c + 1);
        expect(
          (a.$1 - b.$1).abs() + (a.$2 - b.$2).abs(),
          1,
          reason: '$c -> ${c + 1}',
        );
      }
    });

    test('out-of-range cells throw', () {
      expect(() => BoardGeometry.rowCol(0), throwsRangeError);
      expect(() => BoardGeometry.rowCol(101), throwsRangeError);
    });

    test('centres scale with cell size and start pad is below the board', () {
      expect(BoardGeometry.center(1, 10), const Offset(5, 95));
      expect(BoardGeometry.center(100, 10), const Offset(5, 5));
      expect(BoardGeometry.center(0, 10).dy, greaterThan(100));
    });

    test('shared cells get distinct offsets', () {
      for (var n = 2; n <= 4; n++) {
        final offs = {
          for (var i = 0; i < n; i++) BoardGeometry.shareOffset(i, n, 10),
        };
        expect(offs.length, n);
      }
      expect(BoardGeometry.shareOffset(0, 1, 10), Offset.zero);
    });
  });

  group('board layout', () {
    const b = BoardLayout.standard;
    test('standard layout is valid', () => expect(b.validate(), isEmpty));
    test('snakes go down, ladders go up, all on board', () {
      for (final s in b.snakes) {
        expect(s.head, greaterThan(s.tail));
        expect(s.head, inInclusiveRange(2, 99));
        expect(s.tail, inInclusiveRange(1, 98));
      }
      for (final l in b.ladders) {
        expect(l.top, greaterThan(l.bottom));
        expect(l.bottom, inInclusiveRange(1, 99));
        expect(l.top, inInclusiveRange(2, 100));
      }
    });
    test('validation catches broken layouts', () {
      const bad = BoardLayout(
        snakes: [Snake(10, 20), Snake(100, 3), Snake(40, 30)],
        ladders: [Ladder(40, 50), Ladder(60, 101), Ladder(30, 35)],
        specials: {50: SquareEffect.boost},
      );
      final errors = bad.validate().join('|');
      expect(errors, contains('must go down'));
      expect(errors, contains('final square'));
      expect(errors, contains('duplicate start 40'));
      expect(errors, contains('off board'));
      expect(errors, contains('chained'));
      expect(errors, contains('overlaps'));
    });
  });

  group('movement', () {
    test('walks one square at a time from the start pad', () {
      final e = engine();
      final r = e.roll(4);
      expect(r.outcome!.segments.single.kind, SegmentKind.walk);
      expect(r.outcome!.segments.single.path, [1, 2, 3, 4]);
      expect(e.state.players[0].position, 4);
    });

    test('ladder climbs automatically', () {
      final e = engine();
      final r = e.roll(3);
      expect(e.state.players[0].position, 22);
      expect(r.outcome!.segments.map((s) => s.kind), [
        SegmentKind.walk,
        SegmentKind.ladder,
      ]);
      expect(r.outcome!.events, contains(MoveEvent.ladder));
      expect(e.state.players[0].laddersClimbed, 1);
    });

    test('snake slides automatically', () {
      final e = engine();
      e.state.players[0].position = 14;
      final r = e.roll(3);
      expect(e.state.players[0].position, 4);
      expect(r.outcome!.segments.last.kind, SegmentKind.snake);
      expect(e.state.players[0].snakesHit, 1);
    });

    test('every configured snake and ladder transitions correctly', () {
      for (final l in BoardLayout.standard.ladders) {
        final e = engine();
        e.state.players[0].position = l.bottom - 1;
        e.roll(1);
        expect(
          e.state.players[0].position,
          l.top,
          reason: 'ladder ${l.bottom}',
        );
      }
      for (final s in BoardLayout.standard.snakes) {
        final e = engine();
        e.state.players[0].position = s.head - 1;
        e.roll(1);
        expect(e.state.players[0].position, s.tail, reason: 'snake ${s.head}');
      }
    });

    test('classic mode ignores bonus squares', () {
      final e = engine();
      e.state.players[0].position = 9;
      final r = e.roll(3); // 12 is an extra-roll square in Action Mode.
      expect(e.state.players[0].position, 12);
      expect(r.extraTurn, isFalse);
      expect(e.state.current, 1);
    });
  });

  group('turns', () {
    test('turns rotate through all players', () {
      final e = engine(
        players: [
          ...twoPlayers,
          const PlayerSpec(name: 'C', color: TokenColor.green),
        ],
      );
      expect(
        [e.roll(1).nextPlayer, e.roll(1).nextPlayer, e.roll(1).nextPlayer],
        [1, 2, 0],
      );
      expect(e.state.turn, 4);
    });

    test('six grants an extra turn when enabled', () {
      final e = engine();
      final r = e.roll(6);
      expect(r.extraTurn, isTrue);
      expect(e.state.current, 0);
      expect(e.state.players[0].sixesRolled, 1);
    });

    test('six passes the turn when the rule is off', () {
      final e = engine(rules: const GameRules(extraTurnOnSix: false));
      expect(e.roll(6).extraTurn, isFalse);
      expect(e.state.current, 1);
    });

    test('roll during the wrong phase throws', () {
      final e = engine();
      e.state.players[0].position = 98;
      e.roll(2);
      expect(e.state.isOver, isTrue);
      expect(() => e.roll(1), throwsStateError);
      expect(() => e.decide(reroll: false), throwsStateError);
    });

    test('dice values are deterministic with scripted dice', () {
      final a = engine(dice: [3, 5, 2, 6, 1, 4]);
      final b = engine(dice: [3, 5, 2, 6, 1, 4]);
      for (var i = 0; i < 6; i++) {
        a.roll();
        b.roll();
      }
      expect(a.state.toJson(), b.state.toJson());
    });
  });

  group('winning and overshoot', () {
    test('exact roll wins and ends the game', () {
      final e = engine();
      e.state.players[0].position = 97;
      final r = e.roll(3);
      expect(r.won, isTrue);
      expect(e.state.winner, 0);
      expect(e.state.phase, TurnPhase.finished);
      expect(e.state.rankings().first, 0);
    });

    test('overshoot stays put by default', () {
      final e = engine();
      e.state.players[0].position = 97;
      final r = e.roll(5);
      expect(e.state.players[0].position, 97);
      expect(r.outcome!.events, contains(MoveEvent.overshoot));
      expect(r.outcome!.segments, isEmpty);
      expect(e.state.current, 1);
    });

    test('bounce rule walks to 100 and back', () {
      final e = engine(rules: const GameRules(overshoot: OvershootRule.bounce));
      e.state.players[0].position = 96;
      final r = e.roll(6); // 97,98,99,100,99,98
      expect(r.outcome!.segments.first.path, [97, 98, 99, 100, 99, 98]);
      expect(e.state.players[0].position, 98);
      expect(r.won, isFalse);
    });

    test('bounce onto a snake head still bites', () {
      final e = engine(
        rules: const GameRules(
          overshoot: OvershootRule.bounce,
          extraTurnOnSix: false,
        ),
      );
      e.state.players[0].position = 96;
      final r = e.roll(5); // 97, 98, 99, 100, 99 -> 99 is a snake head
      expect(r.outcome!.segments.first.path, [97, 98, 99, 100, 99]);
      expect(r.outcome!.segments.last.kind, SegmentKind.snake);
      expect(e.state.players[0].position, 78);
    });

    test('ladder to a win square counts as a win', () {
      final layout = BoardLayout(
        snakes: const [],
        ladders: const [Ladder(5, 100)],
        specials: const {},
      );
      final g = GameEngine(players: twoPlayers, board: layout);
      expect(g.roll(5).won, isTrue);
      expect(g.state.isOver, isTrue);
    });

    test('rankings order remaining players by position', () {
      final e = engine(
        players: [
          ...twoPlayers,
          const PlayerSpec(name: 'C', color: TokenColor.green),
        ],
      );
      e.state.players[1].position = 40;
      e.state.players[2].position = 70;
      e.state.current = 1;
      e.state.players[1].position = 97;
      e.roll(3);
      expect(e.state.rankings(), [1, 2, 0]);
    });
  });

  group('action mode', () {
    const action = GameRules(mode: GameMode.action);

    test('extra-roll square keeps the turn', () {
      final e = engine(rules: action);
      e.state.players[0].position = 9;
      final r = e.roll(3);
      expect(r.extraTurn, isTrue);
      expect(r.outcome!.events, contains(MoveEvent.extraRollSquare));
    });

    test('boost square moves 3 more and can chain into a ladder', () {
      final e = engine(rules: action);
      e.state.players[0].position = 23;
      final r = e.roll(2); // 25 boost -> 28 ladder -> 55
      expect(r.outcome!.segments.map((s) => s.kind), [
        SegmentKind.walk,
        SegmentKind.boost,
        SegmentKind.ladder,
      ]);
      expect(e.state.players[0].position, 55);
    });

    test('skip square skips the next turn exactly once', () {
      final e = engine(rules: action);
      e.state.players[0].position = 37;
      e.roll(2); // 39 skip
      expect(e.state.players[0].skipNext, isTrue);
      final r = e.roll(1); // B moves, A is skipped, back to B
      expect(r.skipped, [0]);
      expect(e.state.current, 1);
      expect(e.state.players[0].skipNext, isFalse);
      e.roll(1);
      expect(e.state.current, 0);
    });

    test('shield blocks one snake', () {
      final e = engine(rules: action);
      e.state.players[0].position = 11;
      e.roll(3); // 14 shield
      expect(e.state.players[0].shields, 1);
      e.state.current = 0;
      e.state.players[0].position = 15;
      final r = e.roll(2); // 17 snake, blocked
      expect(r.outcome!.events, contains(MoveEvent.shieldBlocked));
      expect(e.state.players[0].position, 17);
      expect(e.state.players[0].shields, 0);
    });

    test('lucky star lets the player keep or re-roll', () {
      final e = engine(rules: action, dice: [5]);
      e.state.players[0].position = 4;
      e.roll(2); // 6 lucky star
      expect(e.state.players[0].rerolls, 1);
      e.state.current = 0;
      final first = e.roll(4); // would go to 10
      expect(first.needsDecision, isTrue);
      expect(e.state.phase, TurnPhase.awaitingDecision);
      final r = e.decide(reroll: true, forced: 2);
      expect(r.roll, 2);
      expect(e.state.players[0].position, 8 + 22); // 8 is a ladder to 30
      expect(e.state.players[0].rerolls, 0);
    });

    test('keeping the roll uses the original value', () {
      final e = engine(rules: action);
      e.state.players[0].rerolls = 1;
      expect(e.roll(2).needsDecision, isTrue);
      final r = e.decide(reroll: false);
      expect(r.roll, 2);
      expect(e.state.players[0].rerolls, 1);
    });
  });

  group('restart and save', () {
    test('restart resets every player', () {
      final e = engine();
      e.roll(5);
      e.roll(3);
      e.restart();
      expect(e.state.players.every((p) => p.position == 0), isTrue);
      expect(e.state.current, 0);
      expect(e.state.players.map((p) => p.spec.name), ['A', 'B']);
    });

    test('state survives a JSON round trip', () {
      final e = engine(rules: const GameRules(mode: GameMode.action));
      e.roll(3);
      e.roll(5);
      e.state.players[1].shields = 1;
      final copy = GameState.fromJson(e.state.toJson());
      expect(copy.toJson(), e.state.toJson());
      final resumed = GameEngine.resume(copy);
      expect(resumed.state.players[0].position, e.state.players[0].position);
    });
  });

  group('AI', () {
    test('AI turns go through the engine like humans', () {
      final e = engine(
        players: const [
          PlayerSpec(
            name: 'Bot',
            color: TokenColor.red,
            type: PlayerType.ai,
            difficulty: AiDifficulty.hard,
          ),
          PlayerSpec(name: 'Me', color: TokenColor.blue),
        ],
        dice: [4],
      );
      final r = e.roll();
      expect(r.player, 0);
      expect(e.state.players[0].position, 4);
    });

    test('classic AI never gets a choice', () {
      final e = engine();
      e.state.players[0].rerolls = 2; // even if set, classic never asks
      expect(e.roll(3).needsDecision, isFalse);
    });

    test('medium and hard AI re-roll to dodge a snake', () {
      for (final d in [AiDifficulty.medium, AiDifficulty.hard]) {
        final e = engine(rules: const GameRules(mode: GameMode.action));
        e.state.players[0].position = 60;
        e.state.players[0].rerolls = 1;
        e.roll(2); // 62 -> snake to 18
        expect(
          AiEngine(random: Random(1)).shouldReroll(e, 2, d),
          isTrue,
          reason: '$d',
        );
      }
    });

    test('hard AI keeps a ladder roll', () {
      final e = engine(rules: const GameRules(mode: GameMode.action));
      e.state.players[0].position = 69;
      e.state.players[0].rerolls = 1;
      e.roll(2); // 71 ladder -> 92
      expect(AiEngine().shouldReroll(e, 2, AiDifficulty.hard), isFalse);
      expect(AiEngine().shouldReroll(e, 2, AiDifficulty.medium), isFalse);
    });

    test('a full AI-only game always finishes', () {
      for (var seed = 0; seed < 40; seed++) {
        final e = GameEngine(
          players: const [
            PlayerSpec(
              name: '1',
              color: TokenColor.red,
              type: PlayerType.ai,
              difficulty: AiDifficulty.easy,
            ),
            PlayerSpec(
              name: '2',
              color: TokenColor.blue,
              type: PlayerType.ai,
              difficulty: AiDifficulty.medium,
            ),
            PlayerSpec(
              name: '3',
              color: TokenColor.yellow,
              type: PlayerType.ai,
              difficulty: AiDifficulty.hard,
            ),
          ],
          rules: GameRules(
            mode: seed.isEven ? GameMode.action : GameMode.classic,
          ),
          dice: SecureDice(Random(seed)),
        );
        final ai = AiEngine(random: Random(seed));
        var guard = 0;
        while (!e.state.isOver && guard++ < 5000) {
          final r = e.roll();
          if (r.needsDecision) {
            e.decide(
              reroll: ai.shouldReroll(
                e,
                r.roll,
                e.state.currentPlayer.spec.difficulty,
              ),
            );
          }
          for (final p in e.state.players) {
            expect(p.position, inInclusiveRange(0, 100));
          }
        }
        expect(e.state.isOver, isTrue, reason: 'seed $seed');
        expect(e.state.players[e.state.winner!].position, 100);
      }
    });
  });
}
