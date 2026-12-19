import 'package:offline_games_platform/games/sorting/prism_pour/src/game/models/board.dart';
import 'package:offline_games_platform/games/sorting/prism_pour/src/game/models/bottle.dart';
import 'package:offline_games_platform/games/sorting/prism_pour/src/game/models/level.dart';

/// Builds a board from strings like 'aabb' (bottom → top). An uppercase
/// letter is a hidden layer. A trailing '/N' sets capacity, '#x' sets a tint.
Board board(List<String> spec, {int capacity = 4}) =>
    Board([for (final s in spec) _bottle(s, capacity)]);

Bottle _bottle(String s, int defaultCap) {
  var cap = defaultCap;
  int? tint;
  var body = s;
  final slash = body.indexOf('/');
  if (slash >= 0) {
    cap = int.parse(body.substring(slash + 1));
    body = body.substring(0, slash);
  }
  final hash = body.indexOf('#');
  if (hash >= 0) {
    tint = body.codeUnitAt(hash + 1) - 97;
    body = body.substring(0, hash);
  }
  return Bottle(
    capacity: cap,
    tint: tint,
    layers: [
      for (final ch in body.split(''))
        ch.toUpperCase() == ch
            ? Layer(ch.toLowerCase().codeUnitAt(0) - 97, hidden: true)
            : Layer(ch.codeUnitAt(0) - 97),
    ],
  );
}

String sig(Bottle b) => b.signature.split(':').last;

LevelConfig level(Board b, {int id = 1, int? limit}) => LevelConfig(
  id: id,
  difficulty: Difficulty.beginner,
  board: b,
  solution: const [],
  moveLimit: limit,
  modes: {if (limit != null) LevelMode.challenge else LevelMode.classic},
);
