import 'package:offline_games_platform/games/arrow/slither_out/logic/level_model.dart';
import 'package:offline_games_platform/games/arrow/slither_out/logic/snake_model.dart';

/// Builds a snake from head-first [x, y] pairs.
SnakeModel snake(int id, List<List<int>> cells, Direction dir) => SnakeModel(
  id: id,
  cells: [for (final c in cells) GridPos(c[0], c[1])],
  direction: dir,
  colorIndex: id,
);

LevelModel level(
  int w,
  int h,
  List<SnakeModel> snakes, {
  Set<GridPos> walls = const {},
  int number = 1,
}) => LevelModel(
  number: number,
  width: w,
  height: h,
  walls: walls,
  snakes: snakes,
);
