import 'package:offline_games_platform/games/arrow/arrow_escape/logic/collision_detector.dart';
import 'package:offline_games_platform/games/arrow/arrow_escape/logic/puzzle_engine.dart';
import 'package:offline_games_platform/games/arrow/arrow_escape/logic/puzzle_solver.dart';
import 'package:offline_games_platform/games/arrow/arrow_escape/logic/arrow_model.dart';
import 'package:offline_games_platform/games/arrow/arrow_escape/logic/game_state.dart';
import 'package:offline_games_platform/games/arrow/arrow_escape/logic/level_model.dart';
import 'package:flutter_test/flutter_test.dart';

ArrowModel arrow(int id, int x, int y, ArrowDirection d, [int len = 1]) =>
    ArrowModel(id: id, head: GridPos(x, y), direction: d, length: len);

LevelModel level(int w, int h, List<ArrowModel> arrows, List<int> solution) =>
    LevelModel(
      id: 1,
      worldId: 1,
      width: w,
      height: h,
      arrows: arrows,
      difficulty: 1,
      solution: solution,
      par: arrows.length,
    );

/// 5x5 board:
///  arrow 0 at (2,2) pointing right, blocked by arrow 1 (vertical, at x=4).
///  arrow 1 at (4,1) pointing up, length 3 (cells (4,1),(4,2),(4,3)).
///  arrow 2 at (0,0) pointing left (free immediately).
LevelModel sample() => level(
  5,
  5,
  [
    arrow(0, 2, 2, ArrowDirection.right),
    arrow(1, 4, 1, ArrowDirection.up, 3),
    arrow(2, 0, 0, ArrowDirection.left),
  ],
  [2, 1, 0],
);

void main() {
  group('ArrowModel', () {
    test('cells extend backwards from the head', () {
      final a = arrow(0, 4, 1, ArrowDirection.up, 3);
      expect(a.cells, [
        const GridPos(4, 1),
        const GridPos(4, 2),
        const GridPos(4, 3),
      ]);
      expect(a.tail, const GridPos(4, 3));
      final l = arrow(1, 1, 0, ArrowDirection.left, 2);
      expect(l.cells, [const GridPos(1, 0), const GridPos(2, 0)]);
    });

    test('json round trip', () {
      final a = arrow(3, 2, 5, ArrowDirection.down, 4);
      final b = ArrowModel.fromJson(3, a.toJson());
      expect(b.head, a.head);
      expect(b.direction, a.direction);
      expect(b.length, a.length);
    });

    test('rejects invalid direction index', () {
      expect(() => ArrowModel.fromJson(0, [0, 0, 7, 1]), throwsFormatException);
    });
  });

  group('CollisionDetector', () {
    test('exit path for all four directions respects bounds', () {
      final d = CollisionDetector(4, 3);
      expect(d.exitPath(arrow(0, 1, 1, ArrowDirection.right)), [
        const GridPos(2, 1),
        const GridPos(3, 1),
      ]);
      expect(d.exitPath(arrow(0, 1, 1, ArrowDirection.left)), [
        const GridPos(0, 1),
      ]);
      expect(d.exitPath(arrow(0, 1, 1, ArrowDirection.up)), [
        const GridPos(1, 0),
      ]);
      expect(d.exitPath(arrow(0, 1, 1, ArrowDirection.down)), [
        const GridPos(1, 2),
      ]);
      expect(d.exitPath(arrow(0, 3, 1, ArrowDirection.right)), isEmpty);
    });

    test('detects overlap and out of bounds placement', () {
      final d = CollisionDetector(3, 3);
      d.place(
        arrow(0, 0, 0, ArrowDirection.left, 3),
      ); // cells (0,0),(1,0),(2,0)
      expect(
        d.canPlace(arrow(1, 1, 1, ArrowDirection.down, 2)),
        isFalse,
      ); // (1,1),(1,0)
      expect(
        d.canPlace(arrow(1, 1, 2, ArrowDirection.down, 2)),
        isTrue,
      ); // (1,2),(1,1)
      expect(
        d.canPlace(arrow(2, 0, 2, ArrowDirection.right, 2)),
        isFalse,
      ); // tail at x=-1
      expect(
        () => d.place(arrow(3, 2, 0, ArrowDirection.up)),
        throwsStateError,
      );
    });

    test('scan finds first blocker and free steps', () {
      final d = CollisionDetector(5, 5);
      final a = arrow(0, 0, 2, ArrowDirection.right);
      final b = arrow(1, 3, 2, ArrowDirection.up);
      d.place(a);
      d.place(b);
      final scan = d.scan(a);
      expect(scan.blockerId, 1);
      expect(scan.freeSteps, 2);
      expect(scan.pathLength, 4);
      d.remove(b);
      expect(d.scan(a).isClear, isTrue);
    });

    test('an arrow never blocks itself', () {
      final d = CollisionDetector(5, 5);
      final a = arrow(0, 2, 2, ArrowDirection.down, 3);
      d.place(a);
      expect(d.scan(a).isClear, isTrue);
    });
  });

  group('PuzzleEngine movement', () {
    test('free arrow escapes and is removed', () {
      final e = PuzzleEngine(sample());
      final r = e.tap(2);
      expect(r, isA<MoveEscaped>());
      expect((r as MoveEscaped).distance, 0);
      expect(e.phase, GamePhase.moving);
      e.settle();
      expect(e.phase, GamePhase.ready);
      expect(e.isActive(2), isFalse);
      expect(e.remainingArrows, 2);
      expect(e.lives, 3);
    });

    test('blocked arrow loses a life and stays', () {
      final e = PuzzleEngine(sample());
      final r = e.tap(0);
      expect(r, isA<MoveBlocked>());
      r as MoveBlocked;
      expect(r.blockerId, 1);
      expect(r.freeSteps, 1);
      expect(r.livesLeft, 2);
      expect(e.isActive(0), isTrue);
      e.settle();
      expect(e.lives, 2);
      expect(e.phase, GamePhase.ready);
    });

    test('input is locked while moving and after removal', () {
      final e = PuzzleEngine(sample());
      e.tap(2);
      expect((e.tap(1) as MoveRejected).reason, RejectReason.busy);
      e.settle();
      expect((e.tap(2) as MoveRejected).reason, RejectReason.alreadyRemoved);
      expect((e.tap(99) as MoveRejected).reason, RejectReason.unknownArrow);
    });

    test('removing the blocker frees the blocked arrow', () {
      final e = PuzzleEngine(sample());
      e.tap(1);
      e.settle();
      expect(e.tap(0), isA<MoveEscaped>());
    });

    test('level completes after all arrows escape', () {
      final e = PuzzleEngine(sample());
      for (final id in [2, 1, 0]) {
        final r = e.tap(id);
        expect(r, isA<MoveEscaped>());
        if (id == 0) expect((r as MoveEscaped).levelCleared, isTrue);
        e.settle();
      }
      expect(e.phase, GamePhase.completed);
      expect(e.moves, 3);
      expect(e.tap(0), isA<MoveRejected>());
    });

    test('three blocked taps fail the level', () {
      final e = PuzzleEngine(sample());
      for (var i = 0; i < 3; i++) {
        e.tap(0);
        e.settle();
      }
      expect(e.lives, 0);
      expect(e.phase, GamePhase.failed);
      expect(e.tap(2), isA<MoveRejected>());
    });
  });

  group('Undo / restart / hint / pause', () {
    test('undo restores the arrangement but not lives', () {
      final e = PuzzleEngine(sample());
      e.tap(0); // blocked
      e.settle();
      e.tap(1);
      e.settle();
      expect(e.remainingArrows, 2);
      expect(e.undo(), isTrue);
      expect(e.remainingArrows, 3);
      expect(e.isActive(1), isTrue);
      expect(e.lives, 2);
      expect(e.tap(0), isA<MoveBlocked>(), reason: 'blocker restored');
    });

    test('multiple undos and empty undo', () {
      final e = PuzzleEngine(sample());
      expect(e.undo(), isFalse);
      e.tap(2);
      e.settle();
      e.tap(1);
      e.settle();
      expect(e.undo(), isTrue);
      expect(e.undo(), isTrue);
      expect(e.undo(), isFalse);
      expect(e.remainingArrows, 3);
      expect(e.undosUsed, 2);
    });

    test('undo is refused during movement', () {
      final e = PuzzleEngine(sample());
      e.tap(2);
      expect(e.canUndo, isFalse);
      expect(e.undo(), isFalse);
    });

    test('restart restores everything', () {
      final e = PuzzleEngine(sample());
      e.tap(0);
      e.settle();
      e.tap(2);
      e.settle();
      e.restart();
      expect(e.lives, 3);
      expect(e.remainingArrows, 3);
      expect(e.moves, 0);
      expect(e.canUndo, isFalse);
      expect(e.phase, GamePhase.ready);
    });

    test('hint returns a free arrow without removing it', () {
      final e = PuzzleEngine(sample());
      final id = e.hint();
      expect(id, isNotNull);
      expect(e.isActive(id!), isTrue);
      expect(PuzzleSolver.freeArrows(5, 5, e.activeArrows), contains(id));
      expect(id, 1, reason: 'arrow 1 unblocks arrow 0, the most helpful move');
      expect(e.hintsUsed, 1);
      expect(e.tap(id), isA<MoveEscaped>());
    });

    test('pause blocks input and resume restores it', () {
      final e = PuzzleEngine(sample());
      e.pause();
      expect(e.phase, GamePhase.paused);
      expect(e.tap(2), isA<MoveRejected>());
      e.resume();
      expect(e.tap(2), isA<MoveEscaped>());
    });

    test('settle while paused keeps the game paused', () {
      final e = PuzzleEngine(sample());
      e.tap(2);
      e.pause();
      e.settle();
      expect(e.phase, GamePhase.paused);
      e.resume();
      expect(e.phase, GamePhase.ready);
    });

    test('snapshot and restore', () {
      final e = PuzzleEngine(sample());
      e.tap(0);
      e.settle();
      e.tap(2);
      e.settle();
      final snap = EngineSnapshot.tryParse(e.snapshot().toJson())!;
      final e2 = PuzzleEngine(sample());
      expect(e2.restore(snap), isTrue);
      expect(e2.lives, 2);
      expect(e2.remainingArrows, 2);
      expect(e2.moves, 2);
      expect(EngineSnapshot.tryParse('garbage'), isNull);
      expect(
        e2.restore(
          EngineSnapshot(
            levelId: 1,
            removed: const [42],
            lives: 3,
            moves: 0,
            hintsUsed: 0,
            undosUsed: 0,
          ),
        ),
        isFalse,
      );
    });
  });

  group('PuzzleSolver', () {
    test('solves a solvable level', () {
      final l = sample();
      final order = PuzzleSolver.solve(l.width, l.height, l.arrows);
      expect(order, isNotNull);
      expect(order!.toSet(), {0, 1, 2});
    });

    test('detects a deadlock (two arrows facing each other)', () {
      final arrows = [
        arrow(0, 1, 0, ArrowDirection.right),
        arrow(1, 2, 0, ArrowDirection.left),
      ];
      expect(PuzzleSolver.solve(4, 1 + 1, arrows), isNull);
      expect(PuzzleSolver.freeArrows(4, 2, arrows), isEmpty);
    });

    test('depth counts dependency waves', () {
      final l = sample();
      expect(PuzzleSolver.depth(l.width, l.height, l.arrows), 2);
    });
  });
}
