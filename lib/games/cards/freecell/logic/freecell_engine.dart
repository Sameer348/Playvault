/// FreeCell solitaire. Pure Dart.
///
/// All 52 cards are dealt face up into eight columns. Cards build down the
/// columns in alternating colours, and up the four foundations by suit.
/// Free cells each hold one card. A run of several cards moves as one
/// when there are enough free cells and empty columns to shuffle it.
library;

import 'dart:math';

import '../../klondike/logic/klondike_engine.dart' show PlayingCard;

enum FcKind { cell, foundation, column }

class FcRef {
  const FcRef(this.kind, this.index);
  final FcKind kind;
  final int index;

  @override
  bool operator ==(Object other) =>
      other is FcRef && other.kind == kind && other.index == index;
  @override
  int get hashCode => kind.index * 16 + index;
  @override
  String toString() => '${kind.name}$index';
}

class FcMove {
  const FcMove(this.from, this.count, this.to);
  final FcRef from;
  final int count;
  final FcRef to;
  @override
  String toString() => 'Move($from×$count→$to)';
}

class FreeCell {
  FreeCell._(this.cells, this.foundations, this.columns, this.moves);

  /// A shuffled deal. With [acesUp] every Ace is moved to the free end of
  /// a column (an easier start). [cellCount] is normally 4.
  factory FreeCell.deal({int? seed, int cellCount = 4, bool acesUp = false}) {
    final rng = Random(seed);
    final deck = [
      for (var s = 0; s < 4; s++)
        for (var r = 1; r <= 13; r++) PlayingCard(s, r),
    ]..shuffle(rng);
    final cols = List.generate(8, (_) => <PlayingCard>[]);
    for (var i = 0; i < 52; i++) {
      cols[i % 8].add(deck[i]);
    }
    if (acesUp) {
      for (var c = 0; c < 8; c++) {
        final aces = cols[c].where((x) => x.rank == 1).toList();
        cols[c]
          ..removeWhere((x) => x.rank == 1)
          ..addAll(aces);
      }
    }
    return FreeCell._(
      List<PlayingCard?>.filled(cellCount, null),
      List.generate(4, (_) => <PlayingCard>[]),
      cols,
      0,
    );
  }

  final List<PlayingCard?> cells;

  /// Foundation i holds suit i.
  final List<List<PlayingCard>> foundations;
  final List<List<PlayingCard>> columns;
  int moves;

  bool get isWon => foundations.every((f) => f.length == 13);

  int get freeCells => cells.where((c) => c == null).length;
  int get emptyColumns => columns.where((c) => c.isEmpty).length;

  /// Longest run that can move at once to [to].
  int capacity(FcRef to) {
    final empty =
        emptyColumns -
        (to.kind == FcKind.column && columns[to.index].isEmpty ? 1 : 0);
    return (freeCells + 1) * (1 << empty);
  }

  static bool _stacks(PlayingCard upper, PlayingCard lower) =>
      lower.rank == upper.rank - 1 && lower.isRed != upper.isRed;

  /// Length of the ordered run at the end of column [c].
  int runLength(int c) {
    final col = columns[c];
    if (col.isEmpty) return 0;
    var n = 1;
    for (var i = col.length - 1; i > 0; i--) {
      if (!_stacks(col[i - 1], col[i])) break;
      n++;
    }
    return n;
  }

  List<PlayingCard> cardsAt(FcRef r) => switch (r.kind) {
    FcKind.cell => [?cells[r.index]],
    FcKind.foundation => foundations[r.index],
    FcKind.column => columns[r.index],
  };

  bool canPick(FcRef from, int count) => switch (from.kind) {
    FcKind.cell => count == 1 && cells[from.index] != null,
    FcKind.foundation => false,
    FcKind.column => count >= 1 && count <= runLength(from.index),
  };

  bool isLegal(FcMove m) {
    if (m.from == m.to || !canPick(m.from, m.count)) return false;
    final src = cardsAt(m.from);
    final first = src[src.length - m.count];
    switch (m.to.kind) {
      case FcKind.cell:
        return m.count == 1 && cells[m.to.index] == null;
      case FcKind.foundation:
        final f = foundations[m.to.index];
        return m.count == 1 &&
            first.suit == m.to.index &&
            first.rank == f.length + 1;
      case FcKind.column:
        final col = columns[m.to.index];
        if (m.count > capacity(m.to)) return false;
        return col.isEmpty || _stacks(col.last, first);
    }
  }

  bool move(FcMove m) {
    if (!isLegal(m)) return false;
    final List<PlayingCard> taken;
    if (m.from.kind == FcKind.cell) {
      taken = [cells[m.from.index]!];
      cells[m.from.index] = null;
    } else {
      final col = columns[m.from.index];
      taken = col.sublist(col.length - m.count);
      col.removeRange(col.length - m.count, col.length);
    }
    switch (m.to.kind) {
      case FcKind.cell:
        cells[m.to.index] = taken.single;
      case FcKind.foundation:
        foundations[m.to.index].add(taken.single);
      case FcKind.column:
        columns[m.to.index].addAll(taken);
    }
    moves++;
    return true;
  }

  /// Where a tap on [from] (moving [count] cards) should send them:
  /// foundation, then a column with cards, then an empty column (moving
  /// the most that fit), then a free cell.
  FcMove? autoMove(FcRef from, int count) {
    if (!canPick(from, count)) return null;
    final src = cardsAt(from);
    final top = src.last;
    if (count == 1) {
      final f = FcRef(FcKind.foundation, top.suit);
      if (isLegal(FcMove(from, 1, f))) return FcMove(from, 1, f);
    }
    for (var c = 0; c < 8; c++) {
      final to = FcRef(FcKind.column, c);
      if (columns[c].isNotEmpty && isLegal(FcMove(from, count, to))) {
        return FcMove(from, count, to);
      }
    }
    // Moving a whole column into an empty one achieves nothing.
    final wholeColumn =
        from.kind == FcKind.column && count == columns[from.index].length;
    if (!wholeColumn) {
      for (var c = 0; c < 8; c++) {
        final to = FcRef(FcKind.column, c);
        if (columns[c].isEmpty) {
          final n = min(count, capacity(to));
          if (isLegal(FcMove(from, n, to)) && n == count) {
            return FcMove(from, n, to);
          }
        }
      }
    }
    if (count == 1 && from.kind != FcKind.cell) {
      for (var i = 0; i < cells.length; i++) {
        if (cells[i] == null) return FcMove(from, 1, FcRef(FcKind.cell, i));
      }
    }
    return null;
  }

  /// A card that can go home with no risk: nothing still on the table
  /// could need it as a place to build on.
  FcMove? safeFoundationMove() {
    bool safe(PlayingCard c) {
      if (c.rank <= 2) return true;
      for (var s = 0; s < 4; s++) {
        final opposite = (s == 1 || s == 2) != c.isRed;
        if (opposite && foundations[s].length < c.rank - 1) return false;
      }
      return true;
    }

    for (var i = 0; i < cells.length; i++) {
      final c = cells[i];
      if (c == null) continue;
      final m = FcMove(
        FcRef(FcKind.cell, i),
        1,
        FcRef(FcKind.foundation, c.suit),
      );
      if (isLegal(m) && safe(c)) return m;
    }
    for (var col = 0; col < 8; col++) {
      if (columns[col].isEmpty) continue;
      final c = columns[col].last;
      final m = FcMove(
        FcRef(FcKind.column, col),
        1,
        FcRef(FcKind.foundation, c.suit),
      );
      if (isLegal(m) && safe(c)) return m;
    }
    return null;
  }

  /// A useful move for the Hint button, or null.
  FcMove? hint() {
    // Anything to a foundation.
    for (final from in _sources()) {
      final c = cardsAt(from).last;
      final m = FcMove(from, 1, FcRef(FcKind.foundation, c.suit));
      if (isLegal(m)) return m;
    }
    // Runs onto a non-empty column, longest first, that uncover something.
    for (var col = 0; col < 8; col++) {
      final run = runLength(col);
      for (var n = run; n >= 1; n--) {
        for (var t = 0; t < 8; t++) {
          if (columns[t].isEmpty) continue;
          final m = FcMove(
            FcRef(FcKind.column, col),
            n,
            FcRef(FcKind.column, t),
          );
          if (isLegal(m)) return m;
        }
      }
    }
    // Free cell cards back onto a column.
    for (var i = 0; i < cells.length; i++) {
      if (cells[i] == null) continue;
      for (var t = 0; t < 8; t++) {
        final m = FcMove(FcRef(FcKind.cell, i), 1, FcRef(FcKind.column, t));
        if (isLegal(m)) return m;
      }
    }
    return null;
  }

  Iterable<FcRef> _sources() sync* {
    for (var i = 0; i < cells.length; i++) {
      if (cells[i] != null) yield FcRef(FcKind.cell, i);
    }
    for (var c = 0; c < 8; c++) {
      if (columns[c].isNotEmpty) yield FcRef(FcKind.column, c);
    }
  }

  // ---- JSON -----------------------------------------------------------------

  static List<int> _ids(List<PlayingCard> l) => [for (final c in l) c.id];
  static List<PlayingCard> _cards(List l) => [
    for (final id in l.cast<int>()) PlayingCard(id ~/ 13, id % 13 + 1),
  ];

  Map<String, Object?> toJson() => {
    'cells': [for (final c in cells) c?.id ?? -1],
    'f': [for (final f in foundations) _ids(f)],
    'c': [for (final c in columns) _ids(c)],
    'm': moves,
  };

  static FreeCell? fromJson(Map<String, Object?> j) {
    try {
      final cells = [
        for (final id in (j['cells']! as List).cast<int>())
          id < 0 ? null : PlayingCard(id ~/ 13, id % 13 + 1),
      ];
      final f = [for (final x in j['f']! as List) _cards(x as List)];
      final c = [for (final x in j['c']! as List) _cards(x as List)];
      final g = FreeCell._(cells, f, c, j['m']! as int);
      final all = <int>{
        for (final x in cells)
          if (x != null) x.id,
        for (final p in [...f, ...c])
          for (final x in p) x.id,
      };
      final count =
          cells.whereType<PlayingCard>().length +
          [...f, ...c].fold<int>(0, (a, p) => a + p.length);
      if (f.length != 4 || c.length != 8 || all.length != 52 || count != 52) {
        return null;
      }
      return g;
    } catch (_) {
      return null;
    }
  }
}
