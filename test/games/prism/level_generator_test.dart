import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/games/sorting/prism_pour/src/game/algorithms/solver.dart';
import 'package:offline_games_platform/games/sorting/prism_pour/src/game/engine/rules.dart';
import 'package:offline_games_platform/games/sorting/prism_pour/src/game/generators/curated_levels.dart';
import 'package:offline_games_platform/games/sorting/prism_pour/src/game/generators/level_generator.dart';
import 'package:offline_games_platform/games/sorting/prism_pour/src/game/generators/level_spec.dart';
import 'package:offline_games_platform/games/sorting/prism_pour/src/game/models/level.dart';

import 'test_utils.dart';

List<LevelConfig> _bundled() {
  final j = jsonDecode(
    File('assets/games/prism_pour/levels.json').readAsStringSync(),
  ) as Map;
  return [
    for (final l in j['levels'] as List)
      LevelConfig.fromJson((l as Map).cast()),
  ];
}

void main() {
  group('Solver', () {
    test('solves a simple board and the solution verifies', () {
      final b = board(['abab', 'baba', '', '']);
      final r = Solver().solve(b)!;
      expect(Solver.verify(b, r.moves), isTrue);
    });

    test('reports an unsolvable board as unsolved', () {
      // Two colours interleaved with no free space at all.
      final b = board(['ab', 'ba'], capacity: 2);
      expect(Solver(maxNodes: 5000).solve(b), isNull);
    });

    test('handles hidden layers using the real rules', () {
      final b = board(['ABa', 'BAb', '', ''], capacity: 3);
      final r = Solver().solve(b)!;
      expect(Solver.verify(b, r.moves), isTrue);
    });

    test('verify rejects an illegal move sequence', () {
      final b = board(['ab', 'ba', '']);
      expect(Solver.verify(b, const []), isFalse);
    });
  });

  group('Reverse scrambling', () {
    test('every strict inverse pour is undone by a legal forward pour', () {
      final spec = LevelSpec.forLevel(120);
      var b = LevelGenerator.solvedBoard(
        spec,
        List.generate(spec.colors, (i) => i),
      );
      final rules = Rules.forBoard(b);
      final rng = Random(3);
      for (var i = 0; i < 40; i++) {
        final moves = LevelGenerator.reverseMoves(b, rules);
        if (moves.isEmpty) break;
        final (d, s, n) = moves[rng.nextInt(moves.length)];
        final next = LevelGenerator.applyReverse(b, d, s, n);
        expect(rules.canPour(next, s, d), isTrue);
        expect(rules.pourAmount(next, s, d), n);
        expect(rules.apply(next, s, d).board.canonicalKey, b.canonicalKey);
        b = next;
      }
    });

    test('generation is deterministic', () {
      final a = LevelGenerator().generate(150);
      final b = LevelGenerator().generate(150);
      expect(a.board.canonicalKey, b.board.canonicalKey);
    });

    test('curated levels are solvable', () {
      for (final id in curatedLevelIds) {
        final b = curatedLevel(id)!;
        expect(Solver().solve(b), isNotNull, reason: 'curated $id');
      }
    });
  });

  group('Bundled levels (assets/games/prism_pour/levels.json)', () {
    final levels = _bundled();

    test('contains at least 1000 sequential levels', () {
      expect(levels.length, greaterThanOrEqualTo(1000));
      for (var i = 0; i < levels.length; i++) {
        expect(levels[i].id, i + 1);
      }
    });

    test('every level is solvable (stored solution replays to a win)', () {
      for (final l in levels) {
        expect(
          Solver.verify(l.board, l.solution),
          isTrue,
          reason: 'level ${l.id}',
        );
      }
    });

    test('valid bottle configurations and colour counts', () {
      for (final l in levels) {
        final counts = l.board.colorCounts();
        final cap = l.board.bottles.map((b) => b.capacity).reduce(max);
        for (final e in counts.entries) {
          expect(e.value, cap, reason: 'level ${l.id} colour ${e.key}');
        }
        expect(counts.keys.every((c) => c >= 0 && c < kMaxColors), isTrue);
        for (final b in l.board.bottles) {
          expect(b.layers.length, lessThanOrEqualTo(b.capacity));
          if (b.tint != null) expect(counts.containsKey(b.tint), isTrue);
        }
        final rules = Rules.forBoard(l.board);
        expect(
          l.board.bottles.any(rules.isComplete),
          isFalse,
          reason: 'level ${l.id} starts with a finished bottle',
        );
        expect(rules.isSolved(l.board), isFalse);
      }
    });

    test('no duplicate puzzles (even with colours relabelled)', () {
      final keys = levels.map((l) => l.board.structuralKey).toSet();
      expect(keys.length, levels.length);
    });

    test('difficulty progresses gradually', () {
      for (var i = 1; i < levels.length; i++) {
        expect(
          levels[i].difficulty.index,
          greaterThanOrEqualTo(levels[i - 1].difficulty.index),
        );
      }
      double avg(Difficulty d, num Function(LevelConfig) f) {
        final xs = levels.where((l) => l.difficulty == d).map(f).toList();
        return xs.reduce((a, b) => a + b) / xs.length;
      }

      for (var d = 1; d < Difficulty.values.length; d++) {
        final prev = Difficulty.values[d - 1], cur = Difficulty.values[d];
        expect(
          avg(cur, (l) => l.colorCount),
          greaterThan(avg(prev, (l) => l.colorCount)),
        );
        expect(avg(cur, (l) => l.par), greaterThan(avg(prev, (l) => l.par)));
      }
    });

    test('no trivial levels', () {
      for (final l in levels.where((l) => !l.curated)) {
        expect(
          l.par,
          greaterThanOrEqualTo(LevelSpec.forLevel(l.id).minSolution),
        );
      }
    });

    test('special mechanics are present and consistent', () {
      final hidden = levels.where((l) => l.isHidden).toList();
      final special = levels.where((l) => l.isSpecial).toList();
      final challenge = levels.where((l) => l.isChallenge).toList();
      expect(hidden.length, greaterThan(100));
      expect(special.length, greaterThan(50));
      expect(challenge.length, greaterThan(20));
      for (final l in hidden) {
        expect(l.board.bottles.any((b) => b.hasHidden), isTrue);
        for (final b in l.board.bottles.where((b) => !b.isEmpty)) {
          expect(b.top!.hidden, isFalse, reason: 'top must be visible');
        }
      }
      for (final l in special) {
        expect(
          l.board.bottles.any((b) => b.tint != null || b.capacity == 2),
          isTrue,
        );
      }
      for (final l in challenge) {
        expect(l.moveLimit, greaterThanOrEqualTo(l.par));
      }
    });
  });
}
