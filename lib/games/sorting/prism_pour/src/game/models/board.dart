import 'bottle.dart';

/// An immutable arrangement of bottles.
class Board {
  Board(List<Bottle> bottles) : bottles = List.unmodifiable(bottles);

  final List<Bottle> bottles;

  int get length => bottles.length;
  Bottle operator [](int i) => bottles[i];

  Board replace(Map<int, Bottle> changes) {
    final next = List<Bottle>.of(bottles);
    changes.forEach((i, b) => next[i] = b);
    return Board(next);
  }

  Board appendBottle(Bottle b) => Board([...bottles, b]);

  /// Count of units per colour across the whole board.
  Map<int, int> colorCounts() {
    final m = <int, int>{};
    for (final b in bottles) {
      for (final l in b.layers) {
        m[l.color] = (m[l.color] ?? 0) + 1;
      }
    }
    return m;
  }

  int get colorCount => colorCounts().length;

  /// Canonical key: bottle order does not matter for the puzzle state.
  String get canonicalKey {
    final sigs = [for (final b in bottles) b.signature]..sort();
    return sigs.join('|');
  }

  /// Key that is also invariant to colour relabelling – used to reject
  /// levels that are the "same puzzle with different paint".
  String get structuralKey {
    final relabel = <int, int>{};
    final sigs = <String>[];
    for (final b in bottles) {
      final s = StringBuffer('${b.capacity}${b.tint == null ? '' : 't'}:');
      for (final l in b.layers) {
        final c = relabel.putIfAbsent(l.color, () => relabel.length);
        if (l.hidden) s.write('?');
        s.write(String.fromCharCode(97 + c));
      }
      sigs.add(s.toString());
    }
    sigs.sort();
    return sigs.join('|');
  }

  List<Object?> toJson() => [for (final b in bottles) b.toJson()];

  factory Board.fromJson(List<Object?> j) =>
      Board([for (final b in j) Bottle.fromJson((b as Map).cast())]);

  @override
  String toString() => 'Board(${bottles.map((b) => b.signature).join(' ')})';
}

/// A single pour, as recorded in history and solutions.
class Move {
  const Move(this.from, this.to);
  final int from;
  final int to;

  @override
  bool operator ==(Object other) =>
      other is Move && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);

  String encode() => '$from-$to';
  static Move decode(String s) {
    final p = s.split('-');
    return Move(int.parse(p[0]), int.parse(p[1]));
  }

  @override
  String toString() => 'Move($from→$to)';
}
