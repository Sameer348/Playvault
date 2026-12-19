import 'dart:math';

import 'level_model.dart';
import 'snake_model.dart';
import 'level_validator.dart';

/// Size and density settings for generating one level.
class GeneratorParams {
  const GeneratorParams({
    required this.width,
    required this.height,
    required this.fill,
    required this.minLen,
    required this.maxLen,
    required this.walls,
    required this.minDepth,
    this.straightBias = 0.6,
  });

  final int width;
  final int height;

  /// Target share of the board covered by snakes (0–1).
  final double fill;
  final int minLen;
  final int maxLen;
  final int walls;

  /// Wanted solution depth (see [ValidationResult.depth]).
  final int minDepth;

  /// Chance that a growing snake keeps going straight instead of turning.
  final double straightBias;

  /// The difficulty curve for levels 1–100 (and beyond, capped at expert).
  factory GeneratorParams.forLevel(int number) {
    final tier = ((number - 1) ~/ 20).clamp(0, 4);
    final k = ((number - 1) % 20) / 19.0; // 0..1 progress inside the tier
    int lerp(int a, int b) => (a + (b - a) * k).round();
    double lerpD(double a, double b) => a + (b - a) * k;
    switch (tier) {
      case 0:
        return GeneratorParams(
          width: lerp(5, 6),
          height: lerp(6, 8),
          fill: lerpD(0.55, 0.72),
          minLen: 2,
          maxLen: lerp(3, 4),
          walls: 0,
          minDepth: lerp(2, 3),
        );
      case 1:
        return GeneratorParams(
          width: lerp(6, 7),
          height: lerp(8, 9),
          fill: lerpD(0.72, 0.8),
          minLen: 2,
          maxLen: lerp(4, 5),
          walls: lerp(0, 2),
          minDepth: lerp(3, 4),
        );
      case 2:
        return GeneratorParams(
          width: lerp(7, 8),
          height: lerp(9, 11),
          fill: lerpD(0.78, 0.85),
          minLen: 3,
          maxLen: lerp(5, 6),
          walls: lerp(1, 4),
          minDepth: lerp(4, 5),
        );
      case 3:
        return GeneratorParams(
          width: lerp(8, 9),
          height: lerp(11, 12),
          fill: lerpD(0.82, 0.88),
          minLen: 3,
          maxLen: lerp(6, 7),
          walls: lerp(2, 5),
          minDepth: lerp(5, 6),
        );
      default:
        return GeneratorParams(
          width: lerp(9, 10),
          height: lerp(12, 14),
          fill: lerpD(0.85, 0.92),
          minLen: 3,
          maxLen: lerp(7, 9),
          walls: lerp(3, 7),
          minDepth: lerp(6, 8),
          straightBias: 0.5,
        );
    }
  }
}

/// Builds solvable levels from a seed.
///
/// Snakes are grown as random walks until the board reaches its target
/// density. Any snake that can never leave is then turned around (head and
/// tail swap) or, failing that, removed, until [LevelValidator] confirms the
/// board can be cleared. Several candidates are made per level and the one
/// closest to the wanted density and depth is kept. Output is deterministic
/// for a given level number, and every level is validated before it is
/// returned, so impossible boards are never shipped.
class LevelGenerator {
  LevelGenerator(this.number, {GeneratorParams? params, int? seed})
    : params = params ?? GeneratorParams.forLevel(number),
      _rng = Random(seed ?? number * 7907 + 17);

  final int number;
  final GeneratorParams params;
  final Random _rng;

  static const paletteSize = 10;

  LevelModel generate({int candidates = 40}) {
    _Candidate? best;
    for (var i = 0; i < candidates; i++) {
      final c = _makeCandidate();
      if (c == null) continue;
      if (best == null || c.score > best.score) best = c;
      if (c.depth >= params.minDepth && c.fill >= params.fill - 0.04) break;
    }
    if (best == null) {
      throw StateError('Could not generate level $number');
    }
    final level = _toLevel(best.walls, best.paths);
    final result = LevelValidator.validate(level);
    if (!result.isSolvable) {
      throw StateError(
        'Generated level $number is not solvable: '
        '${result.errors} stuck=${result.stuckSnakes}',
      );
    }
    return level;
  }

  _Candidate? _makeCandidate() {
    final w = params.width, h = params.height;
    final walls = <GridPos>{};
    var guard = 0;
    while (walls.length < params.walls && guard++ < 500) {
      // Keep walls off the outer ring so the edges stay open as exits.
      final p = GridPos(1 + _rng.nextInt(w - 2), 1 + _rng.nextInt(h - 2));
      // Avoid walls touching each other so they read as distinct rocks.
      final crowded = Direction.values.any((d) => walls.contains(p.step(d)));
      if (!crowded) walls.add(p);
    }

    final occupied = <GridPos>{...walls};
    final paths = <List<GridPos>>[]; // head first
    final target = (params.fill * (w * h - walls.length)).round();
    var covered = 0;

    final cells = [
      for (var y = 0; y < h; y++)
        for (var x = 0; x < w; x++) GridPos(x, y),
    ]..shuffle(_rng);

    for (final start in cells) {
      if (covered >= target) break;
      if (occupied.contains(start)) continue;
      final path = _walk(start, occupied);
      if (path == null) continue;
      paths.add(path);
      occupied.addAll(path);
      covered += path.length;
    }

    _repair(walls, paths);

    // Second pass: try to fill leftover gaps without breaking solvability.
    for (final start in cells) {
      if (_coverage(paths) >= target) break;
      final occ = {...walls, for (final p in paths) ...p};
      if (occ.contains(start)) continue;
      final path = _walk(start, occ);
      if (path == null) continue;
      paths.add(path);
      if (!LevelValidator.isSolvable(_toLevel(walls, paths))) {
        paths[paths.length - 1] = path.reversed.toList();
        if (!LevelValidator.isSolvable(_toLevel(walls, paths))) {
          paths.removeLast();
        }
      }
    }

    if (paths.length < 2) return null;
    final level = _toLevel(walls, paths);
    final result = LevelValidator.validate(level);
    if (!result.isSolvable) return null;
    final fill = _coverage(paths) / (w * h - walls.length);
    return _Candidate(walls, paths, result.depth, fill, params);
  }

  int _coverage(List<List<GridPos>> paths) =>
      paths.fold(0, (sum, p) => sum + p.length);

  /// Grows a snake from [start] as a random walk. Returns the cells head
  /// first, or null when the walk could not reach the minimum length.
  List<GridPos>? _walk(GridPos start, Set<GridPos> occupied) {
    final w = params.width, h = params.height;
    final len = params.minLen + _rng.nextInt(params.maxLen - params.minLen + 1);
    final body = <GridPos>[start]; // tail first while growing
    final used = <GridPos>{start};
    Direction? last;
    while (body.length < len) {
      final options = <Direction>[];
      for (final d in Direction.values) {
        final n = body.last.step(d);
        if (n.x < 0 || n.y < 0 || n.x >= w || n.y >= h) continue;
        if (occupied.contains(n) || used.contains(n)) continue;
        options.add(d);
      }
      if (options.isEmpty) break;
      Direction next;
      if (last != null &&
          options.contains(last) &&
          _rng.nextDouble() < params.straightBias) {
        next = last;
      } else {
        next = options[_rng.nextInt(options.length)];
      }
      final n = body.last.step(next);
      body.add(n);
      used.add(n);
      last = next;
    }
    if (body.length < max(2, params.minLen)) return null;
    return body.reversed.toList();
  }

  /// Turns around, then removes, snakes until the level is solvable.
  void _repair(Set<GridPos> walls, List<List<GridPos>> paths) {
    final flipped = <List<GridPos>>{};
    for (var guard = 0; guard < 1000; guard++) {
      final result = LevelValidator.validate(_toLevel(walls, paths));
      if (result.isSolvable) return;
      final stuck = result.stuckSnakes;
      final pick = stuck[_rng.nextInt(stuck.length)];
      final path = paths[pick];
      if (!flipped.contains(path)) {
        final reversed = path.reversed.toList();
        paths[pick] = reversed;
        flipped.add(reversed);
      } else {
        paths.removeAt(pick);
      }
    }
  }

  LevelModel _toLevel(Set<GridPos> walls, List<List<GridPos>> paths) {
    final colors = _assignColors(paths);
    return LevelModel(
      number: number,
      width: params.width,
      height: params.height,
      walls: walls,
      snakes: [
        for (var i = 0; i < paths.length; i++)
          SnakeModel(
            id: i,
            cells: paths[i],
            direction: Direction.between(paths[i][1], paths[i][0])!,
            colorIndex: colors[i],
          ),
      ],
    );
  }

  /// Gives touching snakes different colours, spreading use evenly.
  List<int> _assignColors(List<List<GridPos>> paths) {
    final owner = <GridPos, int>{};
    for (var i = 0; i < paths.length; i++) {
      for (final c in paths[i]) {
        owner[c] = i;
      }
    }
    final colors = List<int>.filled(paths.length, -1);
    final uses = List<int>.filled(paletteSize, 0);
    for (var i = 0; i < paths.length; i++) {
      final banned = <int>{};
      for (final c in paths[i]) {
        for (final d in Direction.values) {
          final o = owner[c.step(d)];
          if (o != null && o != i && colors[o] >= 0) banned.add(colors[o]);
        }
      }
      var best = -1;
      for (var k = 0; k < paletteSize; k++) {
        final c = (k + i * 3) % paletteSize; // rotate so ties vary
        if (banned.contains(c)) continue;
        if (best < 0 || uses[c] < uses[best]) best = c;
      }
      if (best < 0) best = i % paletteSize;
      colors[i] = best;
      uses[best]++;
    }
    return colors;
  }

  /// Hand-made tutorial boards for the very first levels.
  static LevelModel? handcrafted(int number) {
    List<GridPos> cells(List<List<int>> xy) => [
      for (final p in xy) GridPos(p[0], p[1]),
    ];
    switch (number) {
      case 1:
        // One snake waits for the other: tap the green one first.
        return LevelModel(
          number: 1,
          width: 4,
          height: 5,
          walls: const {},
          snakes: [
            SnakeModel(
              id: 0,
              cells: cells([
                [1, 1],
                [1, 2],
                [1, 3],
              ]),
              direction: Direction.up,
              colorIndex: 0,
            ),
            SnakeModel(
              id: 1,
              cells: cells([
                [2, 2],
                [3, 2],
              ]),
              direction: Direction.left,
              colorIndex: 3,
            ),
          ],
        );
      case 2:
        return LevelModel(
          number: 2,
          width: 5,
          height: 5,
          walls: const {},
          snakes: [
            SnakeModel(
              id: 0,
              cells: cells([
                [2, 0],
                [3, 0],
                [4, 0],
              ]),
              direction: Direction.left,
              colorIndex: 1,
            ),
            SnakeModel(
              id: 1,
              cells: cells([
                [2, 1],
                [2, 2],
                [2, 3],
              ]),
              direction: Direction.up,
              colorIndex: 4,
            ),
            SnakeModel(
              id: 2,
              cells: cells([
                [3, 2],
                [4, 2],
              ]),
              direction: Direction.left,
              colorIndex: 6,
            ),
            SnakeModel(
              id: 3,
              cells: cells([
                [0, 4],
                [1, 4],
                [2, 4],
              ]),
              direction: Direction.left,
              colorIndex: 2,
            ),
          ],
        );
    }
    return null;
  }

  /// The full level for [number]: hand-made for the tutorial, else generated.
  static LevelModel build(int number) =>
      handcrafted(number) ?? LevelGenerator(number).generate();
}

class _Candidate {
  _Candidate(this.walls, this.paths, this.depth, this.fill, GeneratorParams p)
    : score =
          (depth >= p.minDepth ? 1.0 : depth / p.minDepth) * 2 +
          (1 - (fill - p.fill).abs());

  final Set<GridPos> walls;
  final List<List<GridPos>> paths;
  final int depth;
  final double fill;
  final double score;
}
