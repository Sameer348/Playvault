/// Klondike solitaire rules. Pure Dart, unit-testable.
///
/// Piles: one stock, one waste, four foundations (built up by suit from
/// Ace to King) and seven tableau columns (built down in alternating
/// colours; only a King may fill an empty column).
///
/// Scoring follows the familiar "standard" scheme: waste→tableau +5,
/// any card→foundation +10, turning over a tableau card +5,
/// foundation→tableau −15, recycling the waste in Draw 1 −100.
library;

import 'dart:math';

class PlayingCard {
  const PlayingCard(this.suit, this.rank);

  /// 0 ♠, 1 ♥, 2 ♦, 3 ♣.
  final int suit;

  /// 1 (Ace) .. 13 (King).
  final int rank;

  bool get isRed => suit == 1 || suit == 2;
  int get id => suit * 13 + rank - 1;

  static const suits = ['♠', '♥', '♦', '♣'];
  static const ranks = [
    'A',
    '2',
    '3',
    '4',
    '5',
    '6',
    '7',
    '8',
    '9',
    '10',
    'J',
    'Q',
    'K',
  ];
  String get label => '${ranks[rank - 1]}${suits[suit]}';

  @override
  bool operator ==(Object other) => other is PlayingCard && other.id == id;
  @override
  int get hashCode => id;
  @override
  String toString() => label;
}

/// A card in a pile and whether it is face up.
class PileCard {
  PileCard(this.card, {this.faceUp = false});
  final PlayingCard card;
  bool faceUp;
}

enum PileKind { stock, waste, foundation, tableau }

class PileRef {
  const PileRef(this.kind, [this.index = 0]);
  final PileKind kind;
  final int index;

  static const stock = PileRef(PileKind.stock);
  static const waste = PileRef(PileKind.waste);

  @override
  bool operator ==(Object other) =>
      other is PileRef && other.kind == kind && other.index == index;
  @override
  int get hashCode => Object.hash(kind, index);
  @override
  String toString() => '${kind.name}$index';
}

class KlondikeMove {
  const KlondikeMove(this.from, this.count, this.to);
  final PileRef from;
  final int count;
  final PileRef to;
  @override
  String toString() => 'Move($from×$count→$to)';
}

class KlondikeEngine {
  KlondikeEngine._(this.drawCount);

  /// New shuffled deal. Same [seed] → same deal.
  factory KlondikeEngine.deal({int drawCount = 1, required int seed}) {
    final e = KlondikeEngine._(drawCount);
    e.seed = seed;
    final deck = [
      for (var s = 0; s < 4; s++)
        for (var r = 1; r <= 13; r++) PlayingCard(s, r),
    ]..shuffle(Random(seed));
    var i = 0;
    for (var col = 0; col < 7; col++) {
      for (var k = 0; k <= col; k++) {
        e.tableau[col].add(PileCard(deck[i++], faceUp: k == col));
      }
    }
    while (i < deck.length) {
      e.stock.add(PileCard(deck[i++]));
    }
    return e;
  }

  final int drawCount;
  int seed = 0;
  final List<PileCard> stock = [];
  final List<PileCard> waste = [];
  final List<List<PileCard>> foundations = List.generate(4, (_) => []);
  final List<List<PileCard>> tableau = List.generate(7, (_) => []);
  int score = 0;
  int moves = 0;
  int recycles = 0;
  final List<Map<String, Object?>> _undo = [];

  bool get canUndo => _undo.isNotEmpty;
  bool get isWon => foundations.every((f) => f.length == 13);

  List<PileCard> pile(PileRef r) => switch (r.kind) {
    PileKind.stock => stock,
    PileKind.waste => waste,
    PileKind.foundation => foundations[r.index],
    PileKind.tableau => tableau[r.index],
  };

  // ---------------------------------------------------------------- rules

  /// Whether [cards] (bottom first) may be placed on pile [to].
  bool accepts(PileRef to, List<PileCard> cards) {
    if (cards.isEmpty) return false;
    final first = cards.first.card;
    final target = pile(to);
    switch (to.kind) {
      case PileKind.foundation:
        if (cards.length != 1) return false;
        if (target.isEmpty) return first.rank == 1;
        final top = target.last.card;
        return top.suit == first.suit && first.rank == top.rank + 1;
      case PileKind.tableau:
        if (target.isEmpty) return first.rank == 13;
        final top = target.last;
        return top.faceUp &&
            top.card.isRed != first.isRed &&
            first.rank == top.card.rank - 1;
      case PileKind.stock:
      case PileKind.waste:
        return false;
    }
  }

  /// Whether the top [count] cards of [from] can be picked up together.
  bool canPick(PileRef from, int count) {
    final p = pile(from);
    if (count < 1 || count > p.length) return false;
    switch (from.kind) {
      case PileKind.stock:
        return false;
      case PileKind.waste:
      case PileKind.foundation:
        return count == 1;
      case PileKind.tableau:
        final run = p.sublist(p.length - count);
        if (!run.every((c) => c.faceUp)) return false;
        for (var i = 1; i < run.length; i++) {
          final a = run[i - 1].card, b = run[i].card;
          if (a.isRed == b.isRed || b.rank != a.rank - 1) return false;
        }
        return true;
    }
  }

  bool isLegal(KlondikeMove m) =>
      m.from != m.to &&
      canPick(m.from, m.count) &&
      accepts(m.to, pile(m.from).sublist(pile(m.from).length - m.count));

  /// Applies [m]. Returns false (and changes nothing) when illegal.
  bool move(KlondikeMove m) {
    if (!isLegal(m)) return false;
    _snapshot();
    final src = pile(m.from);
    final cards = src.sublist(src.length - m.count);
    src.removeRange(src.length - m.count, src.length);
    pile(m.to).addAll(cards);
    if (m.to.kind == PileKind.foundation) score += 10;
    if (m.from.kind == PileKind.waste && m.to.kind == PileKind.tableau) {
      score += 5;
    }
    if (m.from.kind == PileKind.foundation && m.to.kind == PileKind.tableau) {
      score -= 15;
    }
    if (m.from.kind == PileKind.tableau && src.isNotEmpty && !src.last.faceUp) {
      src.last.faceUp = true;
      score += 5;
    }
    score = max(0, score);
    moves++;
    return true;
  }

  /// Draws from the stock, or recycles the waste when the stock is empty.
  /// Returns false when both are empty.
  bool draw() {
    if (stock.isEmpty && waste.isEmpty) return false;
    _snapshot();
    if (stock.isEmpty) {
      for (final c in waste.reversed) {
        c.faceUp = false;
        stock.add(c);
      }
      waste.clear();
      recycles++;
      if (drawCount == 1) score = max(0, score - 100);
    } else {
      for (var i = 0; i < drawCount && stock.isNotEmpty; i++) {
        final c = stock.removeLast()..faceUp = true;
        waste.add(c);
      }
    }
    moves++;
    return true;
  }

  bool undo() {
    if (_undo.isEmpty) return false;
    _restore(_undo.removeLast());
    moves++;
    return true;
  }

  /// Best place to send the top [count] cards of [from] with one tap:
  /// a foundation first, then a tableau column with cards, then an empty one.
  PileRef? autoTarget(PileRef from, int count) {
    if (!canPick(from, count)) return null;
    final cards = pile(from).sublist(pile(from).length - count);
    if (count == 1 && from.kind != PileKind.foundation) {
      for (var f = 0; f < 4; f++) {
        if (accepts(PileRef(PileKind.foundation, f), cards)) {
          return PileRef(PileKind.foundation, f);
        }
      }
    }
    PileRef? empty;
    for (var t = 0; t < 7; t++) {
      final ref = PileRef(PileKind.tableau, t);
      if (ref == from || !accepts(ref, cards)) continue;
      if (tableau[t].isEmpty) {
        // Moving a King that already heads its own column is pointless.
        final whole =
            from.kind == PileKind.tableau && count == pile(from).length;
        if (!whole) empty ??= ref;
      } else {
        return ref;
      }
    }
    return empty;
  }

  /// A helpful move, or null when only drawing (or nothing) is left.
  KlondikeMove? hint() {
    // 1. Anything to a foundation.
    for (final from in [
      PileRef.waste,
      for (var t = 0; t < 7; t++) PileRef(PileKind.tableau, t),
    ]) {
      if (pile(from).isEmpty) continue;
      for (var f = 0; f < 4; f++) {
        final m = KlondikeMove(from, 1, PileRef(PileKind.foundation, f));
        if (isLegal(m)) return m;
      }
    }
    // 2. Tableau runs that uncover a face-down card or empty a column for a King.
    for (var t = 0; t < 7; t++) {
      final col = tableau[t];
      final firstUp = col.indexWhere((c) => c.faceUp);
      if (firstUp < 0) continue;
      final count = col.length - firstUp;
      final from = PileRef(PileKind.tableau, t);
      final dest = autoTarget(from, count);
      if (dest == null || dest.kind != PileKind.tableau) continue;
      if (firstUp > 0 || tableau[dest.index].isNotEmpty) {
        return KlondikeMove(from, count, dest);
      }
    }
    // 3. Waste onto the tableau.
    if (waste.isNotEmpty) {
      final dest = autoTarget(PileRef.waste, 1);
      if (dest != null) return KlondikeMove(PileRef.waste, 1, dest);
    }
    return null;
  }

  /// True when every remaining card is face up and nothing is in stock or
  /// waste: the rest can be played to the foundations automatically.
  bool get canAutoComplete =>
      !isWon &&
      stock.isEmpty &&
      waste.isEmpty &&
      tableau.every((c) => c.every((p) => p.faceUp));

  /// One automatic foundation move (lowest rank first), or null.
  KlondikeMove? nextAutoMove() {
    KlondikeMove? best;
    var bestRank = 99;
    for (var t = 0; t < 7; t++) {
      final col = tableau[t];
      if (col.isEmpty) continue;
      for (var f = 0; f < 4; f++) {
        final m = KlondikeMove(
          PileRef(PileKind.tableau, t),
          1,
          PileRef(PileKind.foundation, f),
        );
        if (isLegal(m) && col.last.card.rank < bestRank) {
          best = m;
          bestRank = col.last.card.rank;
        }
      }
    }
    return best;
  }

  // ---------------------------------------------------------------- state

  List<List<int>> _enc(List<PileCard> p) => [
    for (final c in p) [c.card.id, c.faceUp ? 1 : 0],
  ];

  static List<PileCard> _dec(Object? raw) => [
    for (final c in raw! as List) _decOne(c as List),
  ];

  static PileCard _decOne(List c) {
    final id = c[0] as int;
    return PileCard(PlayingCard(id ~/ 13, id % 13 + 1), faceUp: c[1] == 1);
  }

  Map<String, Object?> _state() => {
    'stock': _enc(stock),
    'waste': _enc(waste),
    'f': [for (final f in foundations) _enc(f)],
    't': [for (final t in tableau) _enc(t)],
    'score': score,
    'recycles': recycles,
  };

  void _restore(Map<String, Object?> s) {
    stock
      ..clear()
      ..addAll(_dec(s['stock']));
    waste
      ..clear()
      ..addAll(_dec(s['waste']));
    final f = s['f']! as List;
    for (var i = 0; i < 4; i++) {
      foundations[i]
        ..clear()
        ..addAll(_dec(f[i]));
    }
    final t = s['t']! as List;
    for (var i = 0; i < 7; i++) {
      tableau[i]
        ..clear()
        ..addAll(_dec(t[i]));
    }
    score = s['score']! as int;
    recycles = s['recycles']! as int;
  }

  void _snapshot() {
    _undo.add(_state());
    if (_undo.length > 200) _undo.removeAt(0);
  }

  Map<String, Object?> toJson() => {
    'v': 1,
    'draw': drawCount,
    'seed': seed,
    'moves': moves,
    ..._state(),
  };

  static KlondikeEngine? fromJson(Map<String, Object?> j) {
    try {
      if (j['v'] != 1) return null;
      final e = KlondikeEngine._(j['draw']! as int)
        ..seed = j['seed']! as int
        ..moves = j['moves']! as int;
      e._restore(j);
      final ids = <int>{
        for (final p in [e.stock, e.waste, ...e.foundations, ...e.tableau])
          for (final c in p) c.card.id,
      };
      return ids.length == 52 ? e : null;
    } catch (_) {
      return null;
    }
  }
}
