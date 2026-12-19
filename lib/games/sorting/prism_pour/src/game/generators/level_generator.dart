import 'dart:math';

import '../algorithms/solver.dart';
import '../engine/rules.dart';
import '../models/board.dart';
import '../models/bottle.dart';
import '../models/level.dart';
import 'curated_levels.dart';
import 'level_spec.dart';

/// Why a candidate puzzle was rejected (exposed for diagnostics/tests).
enum RejectReason { unsolved, trivial, duplicate, preSorted, notMixed }

/// Builds levels by *reverse scrambling*: start from a solved board and apply
/// moves that are exact inverses of legal pours. Every scrambled state is
/// therefore reachable backwards from a solution, and on top of that every
/// candidate is re-solved by the local [Solver] (with the final hidden/special
/// rules applied) before it is accepted.
class LevelGenerator {
  LevelGenerator({Solver? solver})
    : solver = solver ?? Solver(maxNodes: 200000);

  final Solver solver;
  final Set<String> _seen = {};

  /// How many candidates had to use the shuffled-deal fallback.
  int dealFallbacks = 0;
  final Map<RejectReason, int> rejects = {
    for (final r in RejectReason.values) r: 0,
  };

  /// Registers an existing level so later candidates cannot duplicate it.
  void remember(Board b) => _seen.add(b.structuralKey);

  /// Generates every level 1..[count].
  List<LevelConfig> generateAll({
    int count = kLevelCount,
    void Function(int)? onProgress,
  }) {
    final out = <LevelConfig>[];
    for (var id = 1; id <= count; id++) {
      out.add(generate(id));
      onProgress?.call(id);
    }
    return out;
  }

  /// Generates (or returns the curated version of) level [id].
  LevelConfig generate(int id) {
    final curated = curatedLevel(id);
    final spec = LevelSpec.forLevel(id);
    if (curated != null) {
      final sol = solver.solve(curated);
      if (sol == null) throw StateError('Curated level $id is unsolvable');
      remember(curated);
      return LevelConfig(
        id: id,
        difficulty: spec.difficulty,
        board: curated,
        solution: sol.moves,
        curated: true,
      );
    }

    LevelConfig? best;
    final wanted = spec.milestone ? 4 : 1;
    var found = 0;
    for (var attempt = 0; attempt < 400 && found < wanted; attempt++) {
      final rng = Random(id * 7919 + attempt * 104729);
      final candidate = _candidate(spec, rng);
      if (candidate == null) continue;
      found++;
      if (best == null || candidate.solution.length > best.solution.length) {
        best = candidate;
      }
    }
    if (best == null) throw StateError('Could not generate level $id');
    remember(best.board);
    return best;
  }

  LevelConfig? _candidate(LevelSpec spec, Random rng) {
    // Pick which palette colours this level uses.
    final palette = List.generate(kMaxColors, (i) => i)..shuffle(rng);
    final colors = palette.take(spec.colors).toList();

    final scrambled = _scramble(spec, colors, rng);
    if (scrambled == null) dealFallbacks++;
    var board = scrambled ?? _deal(spec, colors, rng);

    // Reject boards that start with a finished bottle or are barely mixed.
    final rules0 = Rules.forBoard(board);
    if (board.bottles.any(rules0.isComplete)) {
      rejects[RejectReason.preSorted] = rejects[RejectReason.preSorted]! + 1;
      return null;
    }
    if (mixScore(board) < spec.colors * (spec.capacity - 1) * 0.55) {
      rejects[RejectReason.notMixed] = rejects[RejectReason.notMixed]! + 1;
      return null;
    }

    final modes = <LevelMode>{};
    if (spec.miniVial) {
      board = board.appendBottle(Bottle(capacity: 2, shape: BottleShape.vial));
    }
    if (spec.tinted) {
      final tint = colors[rng.nextInt(colors.length)];
      board = board.appendBottle(
        Bottle(capacity: spec.capacity, shape: spec.shape, tint: tint),
      );
    }
    if (spec.special) modes.add(LevelMode.special);
    if (spec.hidden) {
      board = hideLowerLayers(board);
      modes.add(LevelMode.hidden);
    }
    if (spec.challenge) modes.add(LevelMode.challenge);
    if (modes.isEmpty) modes.add(LevelMode.classic);

    final key = board.structuralKey;
    if (_seen.contains(key)) {
      rejects[RejectReason.duplicate] = rejects[RejectReason.duplicate]! + 1;
      return null;
    }

    final result = solver.solve(board);
    if (result == null) {
      rejects[RejectReason.unsolved] = rejects[RejectReason.unsolved]! + 1;
      return null;
    }
    if (result.moves.length < spec.minSolution) {
      rejects[RejectReason.trivial] = rejects[RejectReason.trivial]! + 1;
      return null;
    }

    int? limit;
    if (spec.challenge) {
      final slack = max(3, (result.moves.length * 0.25).round());
      limit = result.moves.length + slack;
    }
    return LevelConfig(
      id: spec.id,
      difficulty: spec.difficulty,
      board: board,
      solution: result.moves,
      modes: modes,
      moveLimit: limit,
    );
  }

  /// Number of colour changes between vertically adjacent layers.
  static int mixScore(Board b) {
    var s = 0;
    for (final bottle in b.bottles) {
      for (var i = 1; i < bottle.layers.length; i++) {
        if (bottle.layers[i].color != bottle.layers[i - 1].color) s++;
      }
    }
    return s;
  }

  /// Hides every layer except the top one in each bottle.
  static Board hideLowerLayers(Board b) => Board([
    for (final bottle in b.bottles)
      bottle.copyWith(
        layers: [
          for (var i = 0; i < bottle.layers.length; i++)
            i < bottle.layers.length - 1
                ? Layer(bottle.layers[i].color, hidden: true)
                : bottle.layers[i],
        ],
      ),
  ]);

  /// The solved starting point: one full bottle per colour plus empties.
  static Board solvedBoard(LevelSpec spec, List<int> colors) => Board([
    for (final c in colors)
      Bottle(
        capacity: spec.capacity,
        shape: spec.shape,
        layers: List.filled(spec.capacity, Layer(c)),
      ),
    for (var i = 0; i < spec.empties; i++)
      Bottle(capacity: spec.capacity, shape: spec.shape),
  ]);

  /// All *inverse pours* from [b]: take n units of the top colour of D and
  /// place them on S, such that the forward pour S→D is legal and moves
  /// exactly n units back (so the forward game can undo the scramble).
  static List<(int d, int s, int n)> reverseMoves(Board b, Rules rules) {
    final out = <(int, int, int)>[];
    for (var d = 0; d < b.length; d++) {
      final dst = b[d];
      if (dst.isEmpty) continue;
      final c = dst.top!.color;
      final run = dst.topRun;
      for (var n = 1; n <= run; n++) {
        // After removal D's top must be empty or c for the forward pour.
        if (n == run && dst.layers.length > n) continue;
        for (var s = 0; s < b.length; s++) {
          if (s == d) continue;
          final src = b[s];
          if (src.freeSpace < n) continue;
          final sameTop = !src.isEmpty && src.top!.color == c;
          final runAfter = n + (sameTop ? src.topRun : 0);
          final spaceAfter = dst.freeSpace + n;
          if (min(runAfter, spaceAfter) != n) continue;
          // S must not become a sealed (complete) bottle.
          if (runAfter == src.layers.length + n &&
              src.layers.length + n == rules.unitsPerColor[c]) {
            continue;
          }
          out.add((d, s, n));
        }
      }
    }
    return out;
  }

  static Board applyReverse(Board b, int d, int s, int n) {
    final dst = b[d], src = b[s];
    final moved = dst.layers.sublist(dst.layers.length - n);
    return b.replace({
      d: dst.copyWith(layers: dst.layers.sublist(0, dst.layers.length - n)),
      s: src.copyWith(layers: [...src.layers, ...moved]),
    });
  }

  /// Reverse scramble, in two phases, starting from the solved board:
  ///
  /// 1. A random walk of *strict inverse pours* (see [reverseMoves]). These
  ///    are exact inverses of legal pours, but they dry up once the tops are
  ///    mixed (an inverse pour needs a run of ≥2 to split).
  /// 2. Single-unit moves (top unit of one bottle onto another bottle with
  ///    space) to mix further, then a consolidation pass that refills
  ///    partially filled bottles until the classic shape is reached.
  ///
  /// Phase 2 does not by itself guarantee solvability, which is why every
  /// candidate is afterwards solved by [Solver] and rejected if unsolvable.
  Board? _scramble(LevelSpec spec, List<int> colors, Random rng) {
    var b = solvedBoard(spec, colors);
    final rules = Rules.forBoard(b);

    // Phase 1 – strict inverse pours.
    for (var i = 0; i < spec.colors * spec.capacity; i++) {
      final moves = reverseMoves(b, rules);
      if (moves.isEmpty) break;
      final (d, s, n) = moves[rng.nextInt(moves.length)];
      b = applyReverse(b, d, s, n);
    }

    // Phase 2 – unit moves biased towards mixing.
    final steps = spec.colors * spec.capacity * 3;
    for (var i = 0; i < steps; i++) {
      final options = <(int, int, double)>[];
      var total = 0.0;
      for (var d = 0; d < b.length; d++) {
        if (b[d].isEmpty) continue;
        final c = b[d].top!.color;
        for (var s = 0; s < b.length; s++) {
          if (s == d || b[s].isFull) continue;
          var w = b[s].isEmpty ? 0.3 : (b[s].top!.color == c ? 0.2 : 3.0);
          w *= 1 + b[s].layers.length * 0.4;
          options.add((d, s, w));
          total += w;
        }
      }
      if (options.isEmpty) break;
      var r = rng.nextDouble() * total;
      var k = 0;
      while (k < options.length - 1 && r > options[k].$3) {
        r -= options[k].$3;
        k++;
      }
      b = applyReverse(b, options[k].$1, options[k].$2, 1);
    }
    return _consolidate(b, rng);
  }

  /// Moves single units out of the emptiest partial bottle into other partial
  /// bottles (preferring a different top colour) until every bottle is either
  /// full or empty. Colour counts are preserved; total units are a multiple
  /// of the capacity, so whenever one partial bottle exists another does too.
  static Board? _consolidate(Board start, Random rng) {
    var b = start;
    for (var guard = 0; guard < 500; guard++) {
      final partial = [
        for (var i = 0; i < b.length; i++)
          if (!b[i].isEmpty && !b[i].isFull) i,
      ];
      if (partial.isEmpty) return b;
      if (partial.length == 1) return null; // unequal capacities – give up
      partial.sort((x, y) => b[x].layers.length.compareTo(b[y].layers.length));
      final from = partial.first;
      final c = b[from].top!.color;
      final targets = partial.skip(1).toList()..shuffle(rng);
      targets.sort((x, y) {
        final dx = b[x].top!.color == c ? 1 : 0;
        final dy = b[y].top!.color == c ? 1 : 0;
        return dx.compareTo(dy);
      });
      b = applyReverse(b, from, targets.first, 1);
    }
    return null;
  }

  /// Fallback: shuffled deal. Still validated by the solver afterwards.
  static Board _deal(LevelSpec spec, List<int> colors, Random rng) {
    final units = [
      for (final c in colors)
        for (var i = 0; i < spec.capacity; i++) c,
    ]..shuffle(rng);
    return Board([
      for (var i = 0; i < colors.length; i++)
        Bottle(
          capacity: spec.capacity,
          shape: spec.shape,
          layers: [
            for (var j = 0; j < spec.capacity; j++)
              Layer(units[i * spec.capacity + j]),
          ],
        ),
      for (var i = 0; i < spec.empties; i++)
        Bottle(capacity: spec.capacity, shape: spec.shape),
    ]);
  }
}
