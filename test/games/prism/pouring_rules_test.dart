import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/sorting/prism_pour/src/game/engine/rules.dart';

import 'test_utils.dart';

void main() {
  group('Pour validation', () {
    test('cannot pour into the same bottle', () {
      final b = board(['ab', '']);
      expect(Rules.forBoard(b).check(b, 0, 0), PourCheck.sameBottle);
    });

    test('source cannot be empty', () {
      final b = board(['', 'a']);
      expect(Rules.forBoard(b).check(b, 0, 1), PourCheck.sourceEmpty);
    });

    test('destination must have space', () {
      final b = board(['ba', 'bbba', 'aa']);
      expect(Rules.forBoard(b).check(b, 0, 1), PourCheck.destinationFull);
    });

    test('top colours must match', () {
      final b = board(['ab', 'ba']);
      expect(Rules.forBoard(b).check(b, 0, 1), PourCheck.colorMismatch);
    });

    test('any colour can go into an empty bottle', () {
      final b = board(['ab', '']);
      expect(Rules.forBoard(b).check(b, 0, 1), PourCheck.ok);
    });

    test('tinted bottle only accepts its colour', () {
      final b = board(['ab', '#a', '#b']);
      final r = Rules.forBoard(b);
      expect(r.check(b, 0, 1), PourCheck.tintMismatch);
      expect(r.check(b, 0, 2), PourCheck.ok);
    });

    test('sealed (complete) bottles cannot be poured from', () {
      final b = board(['aaaa', '']);
      expect(Rules.forBoard(b).check(b, 0, 1), PourCheck.sourceLocked);
    });
  });

  group('Pour amounts', () {
    test('moves the whole contiguous top run', () {
      final b = board(['abbb', 'b', '']);
      final r = Rules.forBoard(b);
      final out = r.apply(b, 0, 2);
      expect(out.amount, 3);
      expect(sig(out.board[0]), 'a');
      expect(sig(out.board[2]), 'bbb');
    });

    test('limited by destination free space', () {
      final b = board(['abbb', 'aab', 'a']);
      final r = Rules.forBoard(b);
      final out = r.apply(b, 0, 1);
      expect(out.amount, 1);
      expect(sig(out.board[0]), 'abb');
      expect(sig(out.board[1]), 'aabb');
    });

    test('only same-colour top run moves, not layers below', () {
      final b = board(['abcc', 'c', 'ab']);
      final out = Rules.forBoard(b).apply(b, 0, 1);
      expect(out.amount, 2);
      expect(sig(out.board[0]), 'ab');
      expect(sig(out.board[1]), 'ccc');
    });

    test('pour into a small vial respects its capacity', () {
      final b = board(['abbb', '/2', 'a', 'aa']);
      final out = Rules.forBoard(b).apply(b, 0, 1);
      expect(out.amount, 2);
      expect(sig(out.board[0]), 'ab');
      expect(sig(out.board[1]), 'bb');
    });

    test('total liquid is conserved', () {
      final b = board(['abba', 'baab', '', '']);
      final r = Rules.forBoard(b);
      final out = r.apply(b, 0, 2);
      expect(out.board.colorCounts(), b.colorCounts());
    });

    test('illegal pour throws instead of corrupting state', () {
      final b = board(['ab', 'ba']);
      expect(() => Rules.forBoard(b).apply(b, 0, 1), throwsStateError);
    });
  });

  group('Hidden layers', () {
    test('hidden layers break the pourable run', () {
      final b = board(['Aa', '']);
      final out = Rules.forBoard(b).apply(b, 0, 1);
      expect(out.amount, 1);
      expect(out.revealed, isTrue);
      expect(out.board[0].layers.single.hidden, isFalse);
    });

    test('only the new top layer is revealed', () {
      final b = board(['ABb', 'a', '']);
      final out = Rules.forBoard(b).apply(b, 0, 2);
      expect(out.board[0].layers[0].hidden, isTrue);
      expect(out.board[0].layers[1].hidden, isFalse);
    });
  });

  group('Completion', () {
    test('solved when every bottle is empty or complete', () {
      final b = board(['aaaa', 'bbbb', '']);
      expect(Rules.forBoard(b).isSolved(b), isTrue);
    });

    test('not solved while a colour is split', () {
      final b = board(['aa', 'aa', 'bbbb']);
      expect(Rules.forBoard(b).isSolved(b), isFalse);
    });

    test('legalMoves lists exactly the valid pours', () {
      final b = board(['ab', 'b', '']);
      final moves = Rules.forBoard(b).legalMoves(b);
      expect(moves.map((m) => '${m.from}${m.to}').toSet(), {
        '01',
        '02',
        '10',
        '12',
      });
    });
  });
}
