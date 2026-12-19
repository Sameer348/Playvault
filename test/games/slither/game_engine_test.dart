import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/arrow/slither_out/logic/game_engine.dart';
import 'package:offline_games_platform/games/arrow/slither_out/logic/snake_model.dart';

import 'helpers.dart';

GameEngine _chain() => GameEngine(
  level(5, 5, [
    snake(0, [
      [2, 3],
      [2, 4],
    ], Direction.up), // blocked by 1
    snake(1, [
      [2, 1],
      [3, 1],
    ], Direction.left), // blocked by 2
    snake(2, [
      [1, 1],
      [1, 2],
    ], Direction.up), // free
  ]),
);

void main() {
  group('GameEngine', () {
    test('a free snake escapes and leaves the board', () {
      final e = _chain();
      final r = e.tapSnake(2);
      expect(r, isA<SnakeEscaped>());
      expect(e.snakeById(2), isNull);
      expect(e.snakeAt(const GridPos(1, 1)), isNull);
      expect(e.state.moves, 1);
      expect(e.state.mistakes, 0);
    });

    test('a blocked snake stays and counts a mistake', () {
      final e = _chain();
      final r = e.tapSnake(0);
      expect(r, isA<SnakeBlocked>());
      expect((r as SnakeBlocked).check.blockingSnakeId, 1);
      expect(e.snakeById(0), isNotNull);
      expect(e.state.mistakes, 1);
      expect(e.state.moves, 0);
    });

    test('tapping a snake that already left does nothing', () {
      final e = _chain();
      e.tapSnake(2);
      expect(e.tapSnake(2), isNull);
      expect(e.tapSnake(99), isNull);
    });

    test('level completes when every snake escapes', () {
      final e = _chain();
      expect((e.tapSnake(2) as SnakeEscaped).levelComplete, isFalse);
      expect((e.tapSnake(1) as SnakeEscaped).levelComplete, isFalse);
      final last = e.tapSnake(0) as SnakeEscaped;
      expect(last.levelComplete, isTrue);
      expect(e.isComplete, isTrue);
      expect(e.state.escapeOrder, [2, 1, 0]);
    });

    test('undo restores the last escaped snake and its blocking effect', () {
      final e = _chain();
      e.tapSnake(2);
      e.tapSnake(1);
      expect(e.canEscape(0), isTrue);
      final back = e.undo();
      expect(back?.id, 1);
      expect(e.snakeAt(const GridPos(2, 1))?.id, 1);
      expect(e.canEscape(0), isFalse);
      expect(e.state.moves, 2); // moves made are not erased
      expect(e.undo()?.id, 2);
      expect(e.undo(), isNull);
      expect(e.canUndo, isFalse);
    });

    test('restart resets snakes and counters', () {
      final e = _chain();
      e.tapSnake(0);
      e.tapSnake(2);
      e.restart();
      expect(e.state.activeSnakes.length, 3);
      expect(e.state.moves, 0);
      expect(e.state.mistakes, 0);
      expect(e.canEscape(2), isTrue);
      expect(e.canEscape(1), isFalse);
    });

    test(
      'hint returns a snake that can move, preferring one that unblocks others',
      () {
        final e = GameEngine(
          level(6, 6, [
            snake(0, [
              [0, 5],
              [1, 5],
            ], Direction.left), // free, unblocks nothing
            snake(1, [
              [2, 1],
              [2, 2],
            ], Direction.up), // free, unblocks 2
            snake(2, [
              [3, 1],
              [4, 1],
            ], Direction.left), // blocked by 1
          ]),
        );
        expect(e.hint()?.id, 1);
        expect(e.state.hintsUsed, 1);
        e.tapSnake(1);
        e.tapSnake(2);
        e.tapSnake(0);
        expect(e.hint(), isNull);
      },
    );

    test('stars depend on mistakes only', () {
      final e = _chain();
      expect(e.state.stars, 3);
      e.tapSnake(0);
      expect(e.state.stars, 2);
      e.tapSnake(0);
      expect(e.state.stars, 2);
      e.tapSnake(1);
      expect(e.state.stars, 1);
    });
  });
}
