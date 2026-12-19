// Ported from hiss_and_climb (same author). Pure Dart.
/// Board configuration: snakes, ladders and Action Mode squares.
library;

/// Action Mode bonus squares. Classic Mode ignores them.
enum SquareEffect {
  /// Roll again immediately.
  extraRoll,

  /// Zoom forward 3 squares.
  boost,

  /// Lose your next turn.
  skip,

  /// Gain a shield that blocks the next snake.
  shield,

  /// Gain a lucky star: you may re-roll one throw later.
  luckyStar,
}

class Snake {
  const Snake(this.head, this.tail);
  final int head;
  final int tail;
}

class Ladder {
  const Ladder(this.bottom, this.top);
  final int bottom;
  final int top;
}

/// The one central place where every snake, ladder and bonus square lives.
class BoardLayout {
  const BoardLayout({
    required this.snakes,
    required this.ladders,
    required this.specials,
  });

  final List<Snake> snakes;
  final List<Ladder> ladders;
  final Map<int, SquareEffect> specials;

  static const int lastCell = 100;

  static const BoardLayout standard = BoardLayout(
    ladders: [
      Ladder(3, 22),
      Ladder(8, 30),
      Ladder(20, 41),
      Ladder(28, 55),
      Ladder(36, 57),
      Ladder(50, 69),
      Ladder(63, 81),
      Ladder(71, 92),
    ],
    snakes: [
      Snake(17, 4),
      Snake(32, 10),
      Snake(48, 26),
      Snake(62, 18),
      Snake(74, 53),
      Snake(88, 67),
      Snake(95, 75),
      Snake(99, 78),
    ],
    specials: {
      6: SquareEffect.luckyStar,
      34: SquareEffect.luckyStar,
      60: SquareEffect.luckyStar,
      12: SquareEffect.extraRoll,
      45: SquareEffect.extraRoll,
      77: SquareEffect.extraRoll,
      25: SquareEffect.boost,
      58: SquareEffect.boost,
      84: SquareEffect.boost,
      39: SquareEffect.skip,
      66: SquareEffect.skip,
      91: SquareEffect.skip,
      14: SquareEffect.shield,
      44: SquareEffect.shield,
      86: SquareEffect.shield,
    },
  );

  Snake? snakeAt(int cell) {
    for (final s in snakes) {
      if (s.head == cell) return s;
    }
    return null;
  }

  Ladder? ladderAt(int cell) {
    for (final l in ladders) {
      if (l.bottom == cell) return l;
    }
    return null;
  }

  /// Returns every rule the layout breaks; empty means valid.
  List<String> validate() {
    final errors = <String>[];
    bool onBoard(int c) => c >= 1 && c <= lastCell;
    final starts = <int>{};
    final ends = <int>{};
    for (final s in snakes) {
      if (!onBoard(s.head) || !onBoard(s.tail)) {
        errors.add('snake ${s.head}->${s.tail} off board');
      }
      if (s.head <= s.tail) {
        errors.add('snake ${s.head}->${s.tail} must go down');
      }
      if (s.head == lastCell) errors.add('snake on the final square');
      if (!starts.add(s.head)) errors.add('duplicate start ${s.head}');
      ends.add(s.tail);
    }
    for (final l in ladders) {
      if (!onBoard(l.bottom) || !onBoard(l.top)) {
        errors.add('ladder ${l.bottom}->${l.top} off board');
      }
      if (l.top <= l.bottom) {
        errors.add('ladder ${l.bottom}->${l.top} must go up');
      }
      if (!starts.add(l.bottom)) errors.add('duplicate start ${l.bottom}');
      ends.add(l.top);
    }
    final chained = starts.intersection(ends);
    if (chained.isNotEmpty) errors.add('chained squares $chained');
    for (final c in specials.keys) {
      if (!onBoard(c) || c == lastCell) errors.add('special $c off board');
      if (starts.contains(c) || ends.contains(c)) {
        errors.add('special $c overlaps snake/ladder');
      }
    }
    return errors;
  }
}
