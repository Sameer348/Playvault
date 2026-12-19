/// Spider solitaire with two decks. Pure Dart.
///
/// Ten columns: the first four get six cards, the rest five, only the top
/// one face up. The other 50 cards form the stock, dealt ten at a time, one
/// onto each column. Any card may go on a card one rank higher; only a run
/// of one suit moves together. A complete King-to-Ace run of one suit is
/// taken off the table. Clear all eight runs to win.
library;

import 'dart:math';

import '../../klondike/logic/klondike_engine.dart' show PlayingCard;

class SpCard {
  SpCard(this.uid, this.card, {this.up = false});

  /// Unique per physical card (two decks share face values).
  final int uid;
  final PlayingCard card;
  bool up;
}

class SpMove {
  const SpMove(this.from, this.count, this.to);
  final int from;
  final int count;
  final int to;
  @override
  String toString() => 'Move(col$from×$count→col$to)';
}

class Spider {
  Spider._(
    this.suits,
    this.columns,
    this.stock,
    this.completed,
    this.moves,
    this.score,
  );

  /// [suits] is 1, 2 or 4.
  factory Spider.deal({int suits = 1, int? seed}) {
    final rng = Random(seed);
    const suitOrder = [0, 1, 3, 2]; // ♠ ♥ ♣ ♦
    final cards = <SpCard>[];
    for (var i = 0; i < 104; i++) {
      final suit = suitOrder[(i ~/ 13) % suits];
      cards.add(SpCard(i, PlayingCard(suit, i % 13 + 1)));
    }
    cards.shuffle(rng);
    final cols = List.generate(10, (_) => <SpCard>[]);
    var k = 0;
    for (var c = 0; c < 10; c++) {
      final n = c < 4 ? 6 : 5;
      for (var i = 0; i < n; i++) {
        cols[c].add(cards[k++]);
      }
      cols[c].last.up = true;
    }
    return Spider._(suits, cols, cards.sublist(k), [], 0, 500);
  }

  final int suits;
  final List<List<SpCard>> columns;
  final List<SpCard> stock;

  /// Suit of each completed run, in the order they were finished.
  final List<int> completed;
  int moves;
  int score;

  bool get isWon => completed.length == 8;
  int get dealsLeft => stock.length ~/ 10;

  /// Length of the face-up, same-suit, descending run at the end of [c].
  int runLength(int c) {
    final col = columns[c];
    if (col.isEmpty || !col.last.up) return 0;
    var n = 1;
    for (var i = col.length - 1; i > 0; i--) {
      final a = col[i - 1], b = col[i];
      if (!a.up ||
          a.card.suit != b.card.suit ||
          a.card.rank != b.card.rank + 1) {
        break;
      }
      n++;
    }
    return n;
  }

  bool canPick(int c, int count) => count >= 1 && count <= runLength(c);

  bool isLegal(SpMove m) {
    if (m.from == m.to || !canPick(m.from, m.count)) return false;
    final src = columns[m.from];
    final first = src[src.length - m.count];
    final dest = columns[m.to];
    return dest.isEmpty || dest.last.card.rank == first.card.rank + 1;
  }

  /// Applies a move. Returns the suit of a run it completed, -1 if none,
  /// or null when the move is not legal.
  int? move(SpMove m) {
    if (!isLegal(m)) return null;
    final src = columns[m.from];
    final taken = src.sublist(src.length - m.count);
    src.removeRange(src.length - m.count, src.length);
    columns[m.to].addAll(taken);
    _flip(m.from);
    moves++;
    score--;
    return _collect(m.to);
  }

  void _flip(int c) {
    if (columns[c].isNotEmpty) columns[c].last.up = true;
  }

  /// Removes a finished King-to-Ace run from the end of [c].
  int _collect(int c) {
    if (runLength(c) < 13) return -1;
    final col = columns[c];
    final suit = col.last.card.suit;
    col.removeRange(col.length - 13, col.length);
    completed.add(suit);
    score += 100;
    _flip(c);
    return suit;
  }

  /// Why the stock cannot be dealt right now, or null if it can.
  String? get dealBlocker {
    if (stock.isEmpty) return 'No cards left to deal.';
    if (columns.any((c) => c.isEmpty)) {
      return 'Fill every empty column before dealing.';
    }
    return null;
  }

  /// Deals one card face up onto each column. Returns the suits of any
  /// runs that completed, or null when dealing is not allowed.
  List<int>? deal() {
    if (dealBlocker != null) return null;
    for (var c = 0; c < 10; c++) {
      columns[c].add(stock.removeLast()..up = true);
    }
    moves++;
    final done = <int>[];
    for (var c = 0; c < 10; c++) {
      final s = _collect(c);
      if (s >= 0) done.add(s);
    }
    return done;
  }

  /// Best place for a tap: a same-suit card, then any fitting card, then
  /// an empty column (unless the run is already a whole column).
  SpMove? autoMove(int from, int count) {
    if (!canPick(from, count)) return null;
    final first = columns[from][columns[from].length - count];
    SpMove? anyFit;
    for (var t = 0; t < 10; t++) {
      if (t == from || columns[t].isEmpty) continue;
      final m = SpMove(from, count, t);
      if (!isLegal(m)) continue;
      if (columns[t].last.card.suit == first.card.suit) return m;
      anyFit ??= m;
    }
    if (anyFit != null) return anyFit;
    if (count == columns[from].length) return null;
    for (var t = 0; t < 10; t++) {
      if (columns[t].isEmpty) return SpMove(from, count, t);
    }
    return null;
  }

  /// A useful move for the Hint button, or null (then dealing may help).
  SpMove? hint() {
    SpMove? best;
    var bestScore = -1 << 30;
    for (var f = 0; f < 10; f++) {
      final run = runLength(f);
      for (var n = run; n >= 1; n--) {
        final first = columns[f][columns[f].length - n];
        final whole = n == columns[f].length;
        final uncovers = !whole && !columns[f][columns[f].length - n - 1].up;
        // Below this card there is already its natural same-suit parent.
        final breaksRun = n < run;
        for (var t = 0; t < 10; t++) {
          if (columns[t].isEmpty) continue;
          final m = SpMove(f, n, t);
          if (!isLegal(m)) continue;
          final sameSuit = columns[t].last.card.suit == first.card.suit;
          // Moving onto an off-suit card from an off-suit parent is a
          // sideways shuffle unless it uncovers something.
          final parent = whole ? null : columns[f][columns[f].length - n - 1];
          // Already resting on a card one higher: moving only helps when
          // it trades an off-suit parent for a same-suit one.
          final natural =
              parent != null &&
              parent.up &&
              parent.card.rank == first.card.rank + 1;
          final pointless =
              natural && (parent.card.suit == first.card.suit || !sameSuit);
          if (pointless || breaksRun && !sameSuit) continue;
          final v =
              (sameSuit ? 50 : 0) + (uncovers ? 30 : 0) + (whole ? 20 : 0) + n;
          if (v > bestScore) {
            bestScore = v;
            best = m;
          }
        }
      }
    }
    return best;
  }

  // ---- JSON -----------------------------------------------------------------

  static List<int> _enc(List<SpCard> l) => [
    for (final c in l)
      (c.uid * 64 + c.card.suit * 16 + c.card.rank) * 2 + (c.up ? 1 : 0),
  ];

  static List<SpCard> _dec(List l) => [
    for (final v in l.cast<int>())
      SpCard(
        v ~/ 2 ~/ 64,
        PlayingCard((v ~/ 2 % 64) ~/ 16, v ~/ 2 % 16),
        up: v.isOdd,
      ),
  ];

  Map<String, Object?> toJson() => {
    's': suits,
    'c': [for (final c in columns) _enc(c)],
    'st': _enc(stock),
    'done': List.of(completed),
    'm': moves,
    'sc': score,
  };

  static Spider? fromJson(Map<String, Object?> j) {
    try {
      final cols = [for (final x in j['c']! as List) _dec(x as List)];
      final stock = _dec(j['st']! as List);
      final done = (j['done']! as List).cast<int>();
      final g = Spider._(
        j['s']! as int,
        cols,
        stock,
        List.of(done),
        j['m']! as int,
        j['sc']! as int,
      );
      final uids = {
        for (final c in [...cols, stock])
          for (final x in c) x.uid,
      };
      final count = [...cols, stock].fold<int>(0, (a, c) => a + c.length);
      if (cols.length != 10 || uids.length != count) return null;
      if (count + done.length * 13 != 104) return null;
      return g;
    } catch (_) {
      return null;
    }
  }
}
