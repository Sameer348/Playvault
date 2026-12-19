import '../engine/rules.dart';
import '../models/board.dart';

/// Result of a solver run.
class SolveResult {
  const SolveResult(this.moves, this.nodes);

  /// Moves that solve the board, in order (indices refer to the board as
  /// given, not a canonical form).
  final List<Move> moves;

  /// Number of states expanded – a rough measure of search difficulty.
  final int nodes;
}

/// Local, offline puzzle solver. It searches over [Rules.apply], so it uses
/// *exactly* the same rules as gameplay (including hidden layers, tinted
/// bottles and sealed bottles). The solver is omniscient about hidden colours,
/// which is what we want for validation and hints.
class Solver {
  Solver({this.maxNodes = 250000});

  final int maxNodes;

  /// Tries weighted A* first (short solutions), then a depth-first search
  /// (finds *a* solution quickly on wide boards). Returns null if no solution
  /// was found within the node budget.
  SolveResult? solve(Board start) {
    final rules = Rules.forBoard(start);
    if (rules.isSolved(start)) return const SolveResult([], 0);
    return _bestFirst(start, rules) ?? _depthFirst(start, rules);
  }

  // Lower-bound-ish heuristic: every extra colour segment needs ≥1 move.
  static int heuristic(Board b) {
    var segments = 0;
    final bottoms = <int>{};
    var duplicateBottoms = 0;
    for (final bottle in b.bottles) {
      final ls = bottle.layers;
      if (ls.isEmpty) continue;
      segments++;
      for (var i = 1; i < ls.length; i++) {
        if (ls[i].color != ls[i - 1].color) segments++;
      }
      if (!bottoms.add(ls.first.color)) duplicateBottoms++;
    }
    return segments - b.colorCount + duplicateBottoms;
  }

  /// Moves worth exploring, best first. Prunes moves that can never help.
  List<Move> orderedMoves(Board b, Rules rules) {
    final scored = <(Move, int)>[];
    for (var f = 0; f < b.length; f++) {
      final src = b[f];
      if (src.isEmpty) continue;
      final run = src.topRun;
      if (run == 0) continue;
      final srcUniformVisible = run == src.layers.length;
      final triedEmpty = <int>{};
      for (var t = 0; t < b.length; t++) {
        if (!rules.canPour(b, f, t)) continue;
        final dst = b[t];
        if (dst.isEmpty) {
          // Pouring a single-colour bottle into an empty one changes nothing
          // (unless the destination is a tinted bottle that "claims" it).
          if (srcUniformVisible &&
              dst.tint == null &&
              dst.capacity == src.capacity) {
            continue;
          }
          // All plain empty bottles of equal capacity are equivalent.
          if (dst.tint == null && !triedEmpty.add(dst.capacity)) continue;
        }
        final amount = rules.pourAmount(b, f, t);
        var score = 0;
        if (!dst.isEmpty) score += 4;
        if (dst.layers.length + amount == dst.capacity &&
            (dst.isEmpty || dst.isUniform)) {
          score += 3;
        }
        if (amount == run) score += 2;
        if (amount == src.layers.length) score += 1;
        if (src.layers.length > amount &&
            src.layers[src.layers.length - amount - 1].hidden) {
          score += 1;
        }
        if (dst.isEmpty) score -= 3;
        scored.add((Move(f, t), score));
      }
    }
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final s in scored) s.$1];
  }

  SolveResult? _bestFirst(Board start, Rules rules) {
    final heap = _Heap();
    final seen = <String, int>{start.canonicalKey: 0};
    var order = 0;
    heap.push(_Node(start, null, null, 0, 2 * heuristic(start), order++));
    var nodes = 0;
    while (heap.isNotEmpty) {
      final node = heap.pop();
      if (rules.isSolved(node.board)) return SolveResult(node.path(), nodes);
      if (++nodes > maxNodes ~/ 2) return null;
      for (final m in orderedMoves(node.board, rules)) {
        final next = rules.apply(node.board, m.from, m.to).board;
        final key = next.canonicalKey;
        final g = node.g + 1;
        final prev = seen[key];
        if (prev != null && prev <= g) continue;
        seen[key] = g;
        heap.push(_Node(next, node, m, g, g + 2 * heuristic(next), order++));
      }
    }
    return null;
  }

  SolveResult? _depthFirst(Board start, Rules rules) {
    final seen = <String>{start.canonicalKey};
    final path = <Move>[];
    var nodes = 0;

    bool dfs(Board b) {
      if (rules.isSolved(b)) return true;
      if (++nodes > maxNodes) return false;
      for (final m in orderedMoves(b, rules)) {
        final next = rules.apply(b, m.from, m.to).board;
        if (!seen.add(next.canonicalKey)) continue;
        path.add(m);
        if (dfs(next)) return true;
        path.removeLast();
        if (nodes > maxNodes) return false;
      }
      return false;
    }

    return dfs(start) ? SolveResult(List.of(path), nodes) : null;
  }

  /// Replays [moves] on [board] and reports whether they legally solve it.
  static bool verify(Board board, List<Move> moves) {
    final rules = Rules.forBoard(board);
    var b = board;
    for (final m in moves) {
      if (!rules.canPour(b, m.from, m.to)) return false;
      b = rules.apply(b, m.from, m.to).board;
    }
    return rules.isSolved(b);
  }
}

class _Node {
  _Node(this.board, this.parent, this.move, this.g, this.f, this.order);
  final Board board;
  final _Node? parent;
  final Move? move;
  final int g;
  final int f;
  final int order;

  List<Move> path() {
    final out = <Move>[];
    _Node? n = this;
    while (n != null && n.move != null) {
      out.add(n.move!);
      n = n.parent;
    }
    return out.reversed.toList();
  }
}

/// Minimal binary min-heap ordered by (f, insertion order).
class _Heap {
  final _items = <_Node>[];
  bool get isNotEmpty => _items.isNotEmpty;

  bool _less(_Node a, _Node b) => a.f != b.f ? a.f < b.f : a.order < b.order;

  void push(_Node n) {
    _items.add(n);
    var i = _items.length - 1;
    while (i > 0) {
      final p = (i - 1) >> 1;
      if (!_less(_items[i], _items[p])) break;
      final t = _items[i];
      _items[i] = _items[p];
      _items[p] = t;
      i = p;
    }
  }

  _Node pop() {
    final top = _items.first;
    final last = _items.removeLast();
    if (_items.isNotEmpty) {
      _items[0] = last;
      var i = 0;
      while (true) {
        final l = 2 * i + 1, r = l + 1;
        var m = i;
        if (l < _items.length && _less(_items[l], _items[m])) m = l;
        if (r < _items.length && _less(_items[r], _items[m])) m = r;
        if (m == i) break;
        final t = _items[i];
        _items[i] = _items[m];
        _items[m] = t;
        i = m;
      }
    }
    return top;
  }
}
