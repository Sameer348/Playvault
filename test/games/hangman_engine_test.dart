import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/word/hangman/logic/hangman_engine.dart';

void main() {
  test('hits reveal letters; misses cost lives', () {
    final g = Hangman('APPLE', 'Fruits', 3);
    expect(g.masked, '_____');
    expect(g.guess('p'), isTrue);
    expect(g.masked, '_PP__');
    expect(g.guess('P'), isNull); // already tried
    expect(g.guess('z'), isFalse);
    expect(g.livesLeft, 2);
    expect(g.guess('1'), isNull);
    for (final l in ['A', 'L', 'E']) {
      g.guess(l);
    }
    expect(g.isWon, isTrue);
    expect(g.guess('Q'), isNull);
  });

  test('running out of lives loses', () {
    final g = Hangman('SUN', 'Space', 2)
      ..guess('X')
      ..guess('Y');
    expect(g.isLost, isTrue);
    expect(g.isOver, isTrue);
  });

  test('random words respect length limits and avoid recent ones', () {
    final rng = Random(1);
    for (var k = 0; k < 50; k++) {
      final g = Hangman.random(lives: 6, minLen: 4, maxLen: 6, rng: rng);
      expect(g.word.length, inInclusiveRange(4, 6));
      expect(g.theme, isNotEmpty);
    }
    final first = Hangman.random(lives: 6, minLen: 5, maxLen: 5, rng: rng);
    final next = Hangman.random(
      lives: 6,
      minLen: 5,
      maxLen: 5,
      avoid: [first.word],
      rng: rng,
    );
    expect(next.word, isNot(first.word));
  });

  test('a hint reveals a letter and costs one life', () {
    final g = Hangman('MANGO', 'Fruits', 6);
    final l = g.hint(Random(2))!;
    expect('MANGO'.contains(l), isTrue);
    expect(g.livesLeft, 5);
    expect(g.misses, 0); // no made-up wrong letter
    expect(Hangman.fromJson(g.toJson())!.livesLeft, 5);
    final last = Hangman('MANGO', 'Fruits', 1);
    expect(last.hint(Random(2)), isNull); // never spends the final life
  });

  test('JSON round trip', () {
    final g = Hangman('TIGER', 'Animals', 6)..guess('E');
    final back = Hangman.fromJson(g.toJson())!;
    expect(back.masked, g.masked);
    expect(Hangman.fromJson({'w': 'bad word'}), isNull);
  });
}
