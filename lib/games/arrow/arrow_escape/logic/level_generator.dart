// Ported from arrow_escape_puzzle (same author). Pure Dart.
/// Deterministic, always-solvable level generation by reverse construction.
///
/// ## Algorithm
///
/// We build the board by *adding* arrows in the reverse of the order in
/// which the player will remove them. When an arrow is added, every arrow
/// already on the board will be removed *after* it, so the new arrow must
/// have a clear exit path with respect to them. We therefore only accept a
/// candidate whose cells are empty and whose exit path is empty. Arrows
/// added later never matter for it, because they are gone by the time it is
/// tapped. The reversed insertion order is thus a valid solution and no
/// generated level can be impossible.
///
/// Difficulty comes from *where* new arrows are placed: each step samples
/// several candidates and prefers ones that sit inside the exit paths of
/// arrows already on the board. That creates blocking relationships and
/// long dependency chains, weighted more heavily in later worlds.
///
/// Pure Dart: used by `tool/generate_levels.dart` and the daily puzzle.
library;

import 'seeded_random.dart';
import 'arrow_model.dart';
import 'level_model.dart';
import 'world_model.dart';
import 'collision_detector.dart';
import 'puzzle_solver.dart';

/// Tuning knobs for one generated level.
class GenParams {
  const GenParams({
    required this.width,
    required this.height,
    required this.targetArrows,
    required this.minLength,
    required this.maxLength,
    required this.blockBias,
    required this.candidates,
  });

  final int width;
  final int height;
  final int targetArrows;
  final int minLength;
  final int maxLength;

  /// Score weight for each existing arrow a candidate would block.
  final double blockBias;

  /// Candidates sampled per placement (more = stronger bias).
  final int candidates;

  /// Parameters for campaign level [levelId] (1..1000).
  ///
  /// Each world has a start and end profile; levels interpolate between
  /// them, and the next world starts roughly where the last one ended.
  factory GenParams.forLevel(int levelId, SeededRandom rng) {
    final world = worldForLevel(levelId).id;
    final t = (levelNumberInWorld(levelId) - 1) / (kLevelsPerWorld - 1);
    final p = _profiles[world - 1];
    int lerp(int a, int b) => (a + (b - a) * t).round();
    final width = lerp(p.w0, p.w1);
    final height = lerp(p.h0, p.h1);
    var target = lerp(p.a0, p.a1);
    // Small deterministic jitter keeps neighbouring levels from feeling identical.
    target = (target + rng.range(-1, 1)).clamp(2, width * height ~/ 2);
    return GenParams(
      width: width,
      height: height,
      targetArrows: target,
      minLength: p.minLen,
      maxLength: p.maxLen,
      blockBias: p.bias,
      candidates: p.candidates,
    );
  }
}

class _Profile {
  const _Profile(
    this.w0,
    this.h0,
    this.w1,
    this.h1,
    this.a0,
    this.a1,
    this.minLen,
    this.maxLen,
    this.bias,
    this.candidates,
  );
  final int w0, h0, w1, h1, a0, a1, minLen, maxLen, candidates;
  final double bias;
}

// width/height at world start -> end, arrows start -> end, lengths, bias.
const List<_Profile> _profiles = [
  _Profile(4, 4, 5, 6, 3, 7, 1, 2, 0.6, 3), // Beginner
  _Profile(5, 6, 6, 7, 6, 11, 1, 3, 1.0, 4), // Easy
  _Profile(6, 7, 6, 8, 10, 15, 1, 3, 1.4, 5), // Normal
  _Profile(6, 8, 7, 9, 13, 19, 1, 3, 1.8, 6), // Intermediate
  _Profile(7, 9, 7, 10, 17, 23, 1, 4, 2.2, 7), // Advanced
  _Profile(7, 10, 8, 10, 21, 27, 1, 4, 2.6, 8), // Expert
  _Profile(8, 10, 8, 11, 25, 31, 1, 4, 3.0, 9), // Master
  _Profile(8, 11, 9, 11, 28, 35, 1, 4, 3.4, 10), // Challenge
  _Profile(9, 11, 9, 12, 30, 36, 1, 4, 3.8, 11), // Extreme
  _Profile(9, 12, 10, 13, 34, 42, 1, 4, 4.2, 12), // Ultimate
];

class LevelGenerator {
  const LevelGenerator._();

  /// Deterministic seed for campaign level [levelId].
  static int seedForLevel(int levelId, int attempt) =>
      levelId * 7919 + attempt * 104729 + 17;

  /// Generates campaign level [levelId]. Same id → same level, always.
  ///
  /// A few deterministic variants are generated and the one with the best
  /// [quality] (deep dependency chains, few free arrows) is kept.
  static LevelModel generateCampaignLevel(int levelId) {
    LevelModel? best;
    var bestQuality = double.negativeInfinity;
    for (var attempt = 0; attempt < 5; attempt++) {
      final rng = SeededRandom(seedForLevel(levelId, attempt));
      final params = GenParams.forLevel(levelId, rng);
      final level = generate(
        id: levelId,
        worldId: worldForLevel(levelId).id,
        difficulty: worldForLevel(levelId).id,
        params: params,
        rng: rng,
      );
      final q = quality(level, params);
      if (q > bestQuality) {
        bestQuality = q;
        best = level;
      }
    }
    return best!;
  }

  /// Higher is a better (more interesting) level for its world.
  static double quality(LevelModel level, GenParams params) {
    final n = level.arrows.length;
    if (n < 2) return double.negativeInfinity;
    final free = PuzzleSolver.freeArrows(
      level.width,
      level.height,
      level.arrows,
    ).length;
    final depth = PuzzleSolver.depth(level.width, level.height, level.arrows);
    final shortfall = (params.targetArrows - n).clamp(0, 999);
    return depth * 2.0 - free / n * 8.0 - shortfall * 3.0;
  }

  /// Core reverse-construction generator.
  static LevelModel generate({
    required int id,
    required int worldId,
    required int difficulty,
    required GenParams params,
    required SeededRandom rng,
    String? dailyKey,
  }) {
    final w = params.width;
    final h = params.height;
    final detector = CollisionDetector(w, h);
    final placed = <ArrowModel>[]; // in insertion order
    // For each cell: indices of placed arrows whose exit path crosses it.
    final coverers = List<List<int>>.generate(w * h, (_) => <int>[]);
    final blockedCount = <int>[]; // later arrows sitting in each arrow's path
    final blocksOthers = <int>[]; // arrows each arrow sits in front of
    final noise = 3.5 - params.blockBias * 0.6; // more randomness when easy

    while (placed.length < params.targetArrows) {
      ArrowModel? bestArrow;
      var bestScore = double.negativeInfinity;
      // Enumerate every legal placement and keep the best-scoring one.
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          if (detector.occupantAt(GridPos(x, y)) != null) continue;
          for (final dir in ArrowDirection.values) {
            for (var len = params.minLength; len <= params.maxLength; len++) {
              final candidate = ArrowModel(
                id: placed.length,
                head: GridPos(x, y),
                direction: dir,
                length: len,
              );
              // Longer won't fit either.
              if (!detector.canPlace(candidate)) break;
              if (!detector.scan(candidate).isClear) break;
              final hit = <int>{};
              for (final c in candidate.cells) {
                hit.addAll(coverers[c.y * w + c.x]);
              }
              var newlyBlocked = 0;
              var chain = 0;
              for (final i in hit) {
                if (blockedCount[i] == 0) newlyBlocked++;
                if (blocksOthers[i] > 0) chain++;
              }
              // Blocking a still-free arrow removes an obvious first move;
              // blocking a blocker lengthens dependency chains.
              final score =
                  newlyBlocked * params.blockBias * 1.5 +
                  hit.length * params.blockBias * 0.4 +
                  chain * params.blockBias * 0.8 +
                  len * 0.4 +
                  rng.nextDouble() * noise;
              if (score > bestScore) {
                bestScore = score;
                bestArrow = candidate;
              }
            }
          }
        }
      }
      if (bestArrow == null) break; // board is full
      final index = placed.length;
      final hit = <int>{};
      for (final c in bestArrow.cells) {
        hit.addAll(coverers[c.y * w + c.x]);
      }
      for (final i in hit) {
        blockedCount[i]++;
      }
      blockedCount.add(0);
      blocksOthers.add(hit.length);
      detector.place(bestArrow);
      placed.add(bestArrow);
      for (final p in detector.exitPath(bestArrow)) {
        coverers[p.y * w + p.x].add(index);
      }
    }

    // Re-number arrows by reading order so ids reveal nothing about the solution.
    final byPosition = List<ArrowModel>.of(placed)
      ..sort(
        (a, b) =>
            a.head.y != b.head.y ? a.head.y - b.head.y : a.head.x - b.head.x,
      );
    final newId = <int, int>{};
    final arrows = <ArrowModel>[];
    for (var i = 0; i < byPosition.length; i++) {
      final a = byPosition[i];
      newId[a.id] = i;
      arrows.add(
        ArrowModel(
          id: i,
          head: a.head,
          direction: a.direction,
          length: a.length,
        ),
      );
    }
    final solution = [for (final a in placed.reversed) newId[a.id]!];

    return LevelModel(
      id: id,
      worldId: worldId,
      width: w,
      height: h,
      arrows: arrows,
      difficulty: difficulty,
      solution: solution,
      par: arrows.length,
      dailyKey: dailyKey,
    );
  }
}
