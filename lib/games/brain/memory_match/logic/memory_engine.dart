/// Memory (concentration) rules. Pure Dart, unit-testable.
library;

import 'dart:math';

enum FlipResult { ignored, first, match, mismatch }

class MemoryEngine {
  MemoryEngine({required this.pairs, int? seed})
    : faces = [
        for (var p = 0; p < pairs; p++) ...[p, p],
      ]..shuffle(Random(seed)),
      matched = List.filled(pairs * 2, false);

  MemoryEngine._(this.pairs, this.faces, this.matched);

  final int pairs;

  /// Face id of each card (each id appears twice).
  final List<int> faces;
  final List<bool> matched;

  /// Cards currently face up and not yet matched (0, 1 or 2 of them).
  final List<int> open = [];
  int moves = 0;
  int streak = 0;
  int bestStreak = 0;

  int get matchedPairs => matched.where((m) => m).length ~/ 2;
  bool get isComplete => matchedPairs == pairs;

  /// Two unmatched cards are showing and must be hidden before going on.
  bool get waiting => open.length == 2;

  bool isFaceUp(int i) => matched[i] || open.contains(i);

  FlipResult flip(int i) {
    if (i < 0 || i >= faces.length || matched[i] || open.contains(i)) {
      return FlipResult.ignored;
    }
    if (waiting) hideMismatch();
    open.add(i);
    if (open.length == 1) return FlipResult.first;
    moves++;
    final a = open[0], b = open[1];
    if (faces[a] == faces[b]) {
      matched[a] = true;
      matched[b] = true;
      open.clear();
      streak++;
      bestStreak = max(bestStreak, streak);
      return FlipResult.match;
    }
    streak = 0;
    return FlipResult.mismatch;
  }

  /// Turns a shown mismatched pair face down again.
  void hideMismatch() {
    if (waiting) open.clear();
  }

  /// Stars: 3 for a near-perfect memory, fewer for many extra moves.
  int get stars {
    final extra = moves - pairs;
    if (extra <= pairs ~/ 2) return 3;
    if (extra <= pairs) return 2;
    return 1;
  }

  Map<String, Object?> toJson() => {
    'v': 1,
    'pairs': pairs,
    'faces': faces,
    'matched': [
      for (var i = 0; i < matched.length; i++)
        if (matched[i]) i,
    ],
    'moves': moves,
    'best': bestStreak,
  };

  static MemoryEngine? fromJson(Map<String, Object?> j) {
    try {
      if (j['v'] != 1) return null;
      final pairs = j['pairs']! as int;
      final faces = (j['faces']! as List).cast<int>();
      if (faces.length != pairs * 2) return null;
      for (var p = 0; p < pairs; p++) {
        if (faces.where((f) => f == p).length != 2) return null;
      }
      final e = MemoryEngine._(pairs, faces, List.filled(pairs * 2, false));
      for (final i in (j['matched']! as List).cast<int>()) {
        e.matched[i] = true;
      }
      e.moves = j['moves']! as int;
      e.bestStreak = j['best']! as int;
      return e;
    } catch (_) {
      return null;
    }
  }
}
