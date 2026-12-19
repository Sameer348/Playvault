import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/sorting/prism_pour/src/game/engine/game_session.dart';
import 'package:offline_games_platform/games/sorting/prism_pour/src/game/engine/rules.dart';

import 'test_utils.dart';

void main() {
  group('GameSession', () {
    test('valid pour updates board, move count and history', () {
      final s = GameSession(level(board(['aabb', 'bbaa', ''])));
      final e = s.pour(0, 2);
      expect(e, isNotNull);
      expect(e!.amount, 2);
      expect(s.moves, 1);
      expect(s.canUndo, isTrue);
      expect(sig(s.board[2]), 'bb');
    });

    test('invalid pour changes nothing', () {
      final s = GameSession(level(board(['ab', 'ba', ''])));
      expect(s.pour(0, 1), isNull);
      expect(s.moves, 0);
      expect(s.canUndo, isFalse);
      expect(s.check(0, 1), PourCheck.colorMismatch);
    });

    test('undo restores the exact previous state', () {
      final s = GameSession(level(board(['aabb', 'bbaa', ''])));
      final before = s.board.canonicalKey;
      s.pour(0, 2);
      s.pour(1, 0);
      expect(s.undo(), isTrue);
      expect(s.undo(), isTrue);
      expect(s.board.canonicalKey, before);
      expect(s.moves, 0);
      expect(s.undo(), isFalse);
    });

    test('restart returns to the initial level layout', () {
      final s = GameSession(level(board(['aabb', 'bbaa', ''])));
      s.pour(0, 2);
      s.addExtraBottle();
      s.restart();
      expect(s.board.length, 3);
      expect(s.moves, 0);
      expect(s.canUndo, isFalse);
      expect(s.canAddExtraBottle, isTrue);
    });

    test('win is detected after the final pour', () {
      final s = GameSession(level(board(['aabb', 'bbaa', ''])));
      s.pour(0, 2);
      expect(s.status, SessionStatus.playing);
      s.pour(1, 0);
      s.pour(1, 2);
      expect(s.status, SessionStatus.won);
      expect(s.pour(0, 1), isNull, reason: 'no moves after winning');
    });

    test('winning reveals all hidden layers', () {
      final s = GameSession(level(board(['ABb', 'Ba', 'a', ''], capacity: 3)));
      s.pour(0, 3); // b → empty, reveals B
      s.pour(0, 3); // b → onto b, reveals A
      s.pour(1, 0); // a → onto a, reveals B
      s.pour(2, 0); // completes a
      s.pour(1, 3); // completes b
      expect(s.status, SessionStatus.won);
      expect(s.board.bottles.every((b) => !b.hasHidden), isTrue);
    });

    test('extra bottle is added once and survives undo', () {
      final s = GameSession(level(board(['ab', 'ba', ''])));
      s.pour(0, 2);
      expect(s.addExtraBottle(), isTrue);
      expect(s.board.length, 4);
      expect(s.addExtraBottle(), isFalse);
      s.undo();
      expect(s.board.length, 4);
      expect(s.board[3].isEmpty, isTrue);
    });

    test('move limit ends a challenge level, assist grants moves', () {
      final s = GameSession(level(board(['abab', 'baba', '', '']), limit: 1));
      s.pour(0, 2);
      expect(s.status, SessionStatus.outOfMoves);
      expect(s.pour(1, 3), isNull);
      expect(s.assist(), AssistResult.addedMoves);
      expect(s.status, SessionStatus.playing);
      expect(s.movesLeft, GameSession.assistMoveBonus);
      expect(s.assist(), AssistResult.unavailable);
    });

    test('assist reveals hidden layers on hidden levels', () {
      final s = GameSession(level(board(['ABa', 'BAb', '', ''], capacity: 3)));
      expect(s.canAssist, isTrue);
      expect(s.assist(), AssistResult.revealedHidden);
      expect(s.board.bottles.any((b) => b.hasHidden), isFalse);
    });

    test('session state round-trips through JSON', () {
      final lvl = level(board(['aabb', 'bbaa', '']));
      final s = GameSession(lvl);
      s.pour(0, 2);
      s.addExtraBottle();
      final restored = GameSession.fromJson(lvl, s.toJson())!;
      expect(restored.board.canonicalKey, s.board.canonicalKey);
      expect(restored.moves, 1);
      expect(restored.canUndo, isTrue);
      expect(restored.boosters.extraBottleUsed, isTrue);
    });

    test('corrupt or foreign saves are rejected', () {
      final lvl = level(board(['aabb', 'bbaa', '']));
      expect(GameSession.fromJson(lvl, {'level': 2}), isNull);
      expect(GameSession.fromJson(lvl, {'level': 1, 'board': 'x'}), isNull);
    });

    test('many pours and undos keep the board consistent', () {
      final s = GameSession(
        level(board(['abcd', 'dcba', 'bdac', 'cadb', '', ''])),
      );
      final counts = s.board.colorCounts();
      for (var i = 0; i < 300; i++) {
        final moves = s.rules.legalMoves(s.board);
        if (moves.isEmpty || i % 7 == 6) {
          s.undo();
        } else {
          final m = moves[i % moves.length];
          s.pour(m.from, m.to);
        }
        expect(s.board.colorCounts(), counts);
        if (s.status != SessionStatus.playing) s.restart();
      }
    });
  });
}
