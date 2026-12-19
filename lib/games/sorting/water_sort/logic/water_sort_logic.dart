import 'dart:math';

import '../../../../core/game_module.dart';

/// Pure Water Sort rules: no Flutter, no Flame, fully unit-testable.
///
/// Tubes are lists of colour ids from bottom (index 0) to top.
class PourMove {
  const PourMove(this.from, this.to, this.amount);
  final int from;
  final int to;
  final int amount;

  @override
  String toString() => 'PourMove($from→$to ×$amount)';
}

class WaterSortLogic {
  WaterSortLogic({
    required this.level,
    required this.difficulty,
    required List<List<int>> tubes,
    this.capacity = 4,
    this.moves = 0,
    List<PourMove>? history,
    this.hintsUsed = 0,
  }) : tubes = tubes.map((t) => [...t]).toList(),
       history = history ?? [];

  final int level;
  final Difficulty difficulty;
  final int capacity;
  final List<List<int>> tubes;
  final List<PourMove> history;
  int moves;
  int hintsUsed;

  // Cached winning line so repeated hints follow one consistent plan
  // instead of re-searching (which could suggest moves that go in circles).
  List<PourMove> _plan = [];
  String? _planKey;
  String get _exactKey => tubes.map((t) => t.join(',')).join('|');

  // ---------------------------------------------------------------- level gen

  static int colorCountFor(int level, Difficulty d) => switch (d) {
    Difficulty.easy => min(3 + (level + 1) ~/ 3, 7),
    Difficulty.medium => min(5 + level ~/ 3, 10),
    Difficulty.hard => min(7 + level ~/ 3, 12),
  };

  /// Deterministic, always-solvable level. Same (level, difficulty) gives
  /// the same puzzle, so a level can be restarted or shared.
  factory WaterSortLogic.generate(int level, Difficulty difficulty) {
    final colors = colorCountFor(level, difficulty);
    const capacity = 4;
    var seed = level * 7919 + difficulty.index * 104729 + 17;
    for (var attempt = 0; attempt < 200; attempt++, seed += 31) {
      final rng = Random(seed);
      final pool = [
        for (var c = 0; c < colors; c++)
          for (var i = 0; i < capacity; i++) c,
      ]..shuffle(rng);
      final tubes = [
        for (var t = 0; t < colors; t++)
          pool.sublist(t * capacity, (t + 1) * capacity),
        <int>[],
        <int>[],
      ];
      final candidate = WaterSortLogic(
        level: level,
        difficulty: difficulty,
        tubes: tubes,
      );
      // Reject puzzles that start with a finished tube (too easy) or
      // that the solver can't crack within budget (possibly unsolvable).
      if (candidate.tubes.any(candidate._isTubeComplete)) continue;
      if (solve(candidate.tubes, capacity, nodeLimit: 60000) != null) {
        return candidate;
      }
    }
    throw StateError('Could not generate a solvable level $level');
  }

  // ---------------------------------------------------------------- rules

  bool _isTubeComplete(List<int> t) =>
      t.length == capacity && t.every((c) => c == t.first);

  bool isTubeComplete(int i) => _isTubeComplete(tubes[i]);

  bool get isSolved => tubes.every((t) => t.isEmpty || _isTubeComplete(t));

  static int topRun(List<int> t) {
    if (t.isEmpty) return 0;
    var n = 1;
    for (var i = t.length - 2; i >= 0 && t[i] == t.last; i--) {
      n++;
    }
    return n;
  }

  static bool canPourInto(List<int> from, List<int> to, int capacity) {
    if (from.isEmpty || to.length >= capacity) return false;
    return to.isEmpty || to.last == from.last;
  }

  bool canPour(int from, int to) =>
      from != to &&
      from >= 0 &&
      to >= 0 &&
      from < tubes.length &&
      to < tubes.length &&
      canPourInto(tubes[from], tubes[to], capacity);

  /// How many layers a pour from→to would move (0 if illegal).
  int pourAmount(int from, int to) {
    if (!canPour(from, to)) return 0;
    return min(topRun(tubes[from]), capacity - tubes[to].length);
  }

  PourMove? pour(int from, int to) {
    final amount = pourAmount(from, to);
    if (amount == 0) return null;
    final color = tubes[from].last;
    tubes[from].removeRange(tubes[from].length - amount, tubes[from].length);
    tubes[to].addAll(List.filled(amount, color));
    final move = PourMove(from, to, amount);
    history.add(move);
    moves++;
    if (_plan.isNotEmpty && _plan.first.from == from && _plan.first.to == to) {
      _plan.removeAt(0);
      _planKey = _exactKey;
    } else {
      _plan = [];
      _planKey = null;
    }
    return move;
  }

  /// Reverses the last pour. Returns it, or null if there is nothing to undo.
  PourMove? undo() {
    if (history.isEmpty) return null;
    final m = history.removeLast();
    _plan = [];
    _planKey = null;
    final color = tubes[m.to].last;
    tubes[m.to].removeRange(tubes[m.to].length - m.amount, tubes[m.to].length);
    tubes[m.from].addAll(List.filled(m.amount, color));
    moves++; // undo still costs a move, so it can't be used to farm score
    return m;
  }

  bool get hasLegalMove {
    for (var a = 0; a < tubes.length; a++) {
      for (var b = 0; b < tubes.length; b++) {
        if (_isUsefulMove(tubes, a, b, capacity)) return true;
      }
    }
    return false;
  }

  /// Next move on a winning path from the current position, or null when
  /// the position is lost (player must undo or restart).
  PourMove? hint() {
    if (_plan.isEmpty || _planKey != _exactKey) {
      final path = solve(tubes, capacity, nodeLimit: 120000);
      if (path == null || path.isEmpty) return null;
      _plan = path;
      _planKey = _exactKey;
    }
    return _plan.first;
  }

  /// Stars for a finished level: compares moves with the colour count.
  int get stars {
    final colors = tubes.where((t) => t.isNotEmpty).length;
    if (moves <= colors * 2 + 2 && hintsUsed == 0) return 3;
    if (moves <= colors * 3 + 4) return 2;
    return 1;
  }

  // ---------------------------------------------------------------- solver

  static bool _isUsefulMove(List<List<int>> t, int a, int b, int cap) {
    if (a == b || !canPourInto(t[a], t[b], cap)) return false;
    final src = t[a];
    final run = topRun(src);
    // Moving a whole single-colour tube into an empty tube changes nothing.
    if (t[b].isEmpty && run == src.length) return false;
    // Never break a finished tube.
    if (src.length == cap && run == cap) return false;
    return true;
  }

  static String _key(List<List<int>> t) {
    final parts = t.map((x) => x.join(',')).toList()..sort();
    return parts.join('|');
  }

  /// Depth-first search with a visited set (tube order is ignored in the key).
  /// Returns the move list, or null if no solution within [nodeLimit].
  static List<PourMove>? solve(
    List<List<int>> start,
    int capacity, {
    int nodeLimit = 100000,
  }) {
    final tubes = start.map((t) => [...t]).toList();
    final seen = <String>{};
    final path = <PourMove>[];
    var nodes = 0;

    bool solved() => tubes.every(
      (t) =>
          t.isEmpty || (t.length == capacity && t.every((c) => c == t.first)),
    );

    bool dfs() {
      if (solved()) return true;
      if (++nodes > nodeLimit) return false;
      if (!seen.add(_key(tubes))) return false;

      // Order: pours onto a matching colour first, empty tubes last.
      final candidates = <PourMove>[];
      for (var a = 0; a < tubes.length; a++) {
        for (var b = 0; b < tubes.length; b++) {
          if (!_isUsefulMove(tubes, a, b, capacity)) continue;
          final amt = min(topRun(tubes[a]), capacity - tubes[b].length);
          candidates.add(PourMove(a, b, amt));
        }
      }
      candidates.sort((x, y) {
        int score(PourMove m) => (tubes[m.to].isEmpty ? 0 : 10) + m.amount;
        return score(y).compareTo(score(x));
      });

      var triedEmpty = false;
      for (final m in candidates) {
        // All empty tubes are equivalent: only try one of them.
        if (tubes[m.to].isEmpty) {
          if (triedEmpty) continue;
          triedEmpty = true;
        }
        final color = tubes[m.from].last;
        tubes[m.from].removeRange(
          tubes[m.from].length - m.amount,
          tubes[m.from].length,
        );
        tubes[m.to].addAll(List.filled(m.amount, color));
        path.add(m);
        if (dfs()) return true;
        path.removeLast();
        tubes[m.to].removeRange(
          tubes[m.to].length - m.amount,
          tubes[m.to].length,
        );
        tubes[m.from].addAll(List.filled(m.amount, color));
        if (nodes > nodeLimit) return false;
      }
      return false;
    }

    return dfs() ? path : null;
  }

  // ---------------------------------------------------------------- save/load

  Map<String, dynamic> toJson() => {
    'v': 1,
    'level': level,
    'difficulty': difficulty.name,
    'capacity': capacity,
    'tubes': tubes,
    'moves': moves,
    'hints': hintsUsed,
    'history': [
      for (final m in history) [m.from, m.to, m.amount],
    ],
  };

  static WaterSortLogic? fromJson(Map<String, dynamic> j) {
    try {
      if (j['v'] != 1) return null;
      final tubes = (j['tubes'] as List)
          .map((t) => (t as List).map((e) => e as int).toList())
          .toList();
      final history = (j['history'] as List)
          .map((m) => m as List)
          .map((m) => PourMove(m[0] as int, m[1] as int, m[2] as int))
          .toList();
      return WaterSortLogic(
        level: j['level'] as int,
        difficulty: Difficulty.values.byName(j['difficulty'] as String),
        capacity: j['capacity'] as int,
        tubes: tubes,
        moves: j['moves'] as int,
        hintsUsed: j['hints'] as int? ?? 0,
        history: history,
      );
    } catch (_) {
      return null;
    }
  }
}
