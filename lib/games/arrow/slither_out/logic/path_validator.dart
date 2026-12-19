import 'snake_model.dart';
import 'collision_detector.dart';

/// Result of checking a snake's escape route.
class PathCheck {
  const PathCheck({
    required this.route,
    required this.freeCells,
    this.blockedAt,
    this.blockingSnakeId,
    this.blockedByWall = false,
  });

  /// Every cell from just ahead of the head to the board edge.
  final List<GridPos> route;

  /// How many route cells are free before the first obstruction
  /// (equals route.length when the route is clear).
  final int freeCells;

  /// The first obstructed cell, or null when the route is clear.
  final GridPos? blockedAt;

  /// The snake that blocks the route (null for walls or a clear route).
  final int? blockingSnakeId;

  final bool blockedByWall;

  bool get isClear => blockedAt == null;
}

/// Computes and validates escape routes.
///
/// A snake escapes by moving straight ahead in its direction: its head
/// travels through every cell between it and the board edge, and the body
/// follows along that same line. The route is therefore clear exactly when
/// none of those cells holds a wall or a snake. The snake's own body counts
/// as an obstruction too (a head pointing back at its own coil can never
/// get out), which keeps the rule simple and predictable for players.
class PathValidator {
  const PathValidator._();

  static List<GridPos> escapeRoute(SnakeModel snake, int width, int height) {
    final route = <GridPos>[];
    var p = snake.head.step(snake.direction);
    while (p.x >= 0 && p.y >= 0 && p.x < width && p.y < height) {
      route.add(p);
      p = p.step(snake.direction);
    }
    return route;
  }

  static PathCheck check(SnakeModel snake, CollisionDetector board) {
    final route = escapeRoute(snake, board.width, board.height);
    for (var i = 0; i < route.length; i++) {
      final cell = route[i];
      if (board.isWall(cell)) {
        return PathCheck(
          route: route,
          freeCells: i,
          blockedAt: cell,
          blockedByWall: true,
        );
      }
      final owner = board.snakeAt(cell);
      if (owner != null) {
        return PathCheck(
          route: route,
          freeCells: i,
          blockedAt: cell,
          blockingSnakeId: owner,
        );
      }
    }
    return PathCheck(route: route, freeCells: route.length);
  }
}
