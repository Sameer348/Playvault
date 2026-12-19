import '../models/board.dart';
import '../models/bottle.dart';
import '../models/level.dart';
import 'rules.dart';

/// Status of a session.
enum SessionStatus { playing, won, outOfMoves }

/// Record of one pour that happened in a session (for animation + undo).
class PourEvent {
  const PourEvent({
    required this.move,
    required this.amount,
    required this.color,
    required this.revealed,
    required this.before,
    required this.after,
  });

  final Move move;
  final int amount;
  final int color;
  final bool revealed;
  final Board before;
  final Board after;
}

/// Free boosters that are limited per level to keep puzzles meaningful.
class BoosterState {
  BoosterState({this.extraBottleUsed = false, this.assistUsed = false});
  bool extraBottleUsed;
  bool assistUsed;

  Map<String, Object?> toJson() => {'x': extraBottleUsed, 'a': assistUsed};
  factory BoosterState.fromJson(Map<String, Object?> j) =>
      BoosterState(extraBottleUsed: j['x'] == true, assistUsed: j['a'] == true);
}

/// What the Assist booster did.
enum AssistResult { revealedHidden, addedMoves, unavailable }

/// A single play-through of a level. Pure Dart – UI independent.
class GameSession {
  GameSession(this.level, {this.maxHistory = 500})
    : rules = Rules.forBoard(level.board),
      _board = level.board,
      _moveLimit = level.moveLimit;

  /// Extra moves granted by the Assist booster on challenge levels.
  static const assistMoveBonus = 5;

  final LevelConfig level;
  final Rules rules;
  final int maxHistory;

  Board _board;
  final List<Board> _history = [];
  int _moves = 0;
  int? _moveLimit;
  BoosterState boosters = BoosterState();
  int undoCount = 0;
  int hintCount = 0;

  Board get board => _board;
  int get moves => _moves;
  int? get moveLimit => _moveLimit;
  int? get movesLeft => _moveLimit == null ? null : _moveLimit! - _moves;
  bool get canUndo => _history.isNotEmpty;
  int get historyLength => _history.length;

  SessionStatus get status {
    if (rules.isSolved(_board)) return SessionStatus.won;
    if (_moveLimit != null && _moves >= _moveLimit!) {
      return SessionStatus.outOfMoves;
    }
    return SessionStatus.playing;
  }

  PourCheck check(int from, int to) => rules.check(_board, from, to);

  /// Performs a pour. Returns null (and changes nothing) if it is illegal
  /// or the session is already over.
  PourEvent? pour(int from, int to) {
    if (status != SessionStatus.playing) return null;
    if (rules.check(_board, from, to) != PourCheck.ok) return null;
    final before = _board;
    final out = rules.apply(_board, from, to);
    _history.add(before);
    if (_history.length > maxHistory) _history.removeAt(0);
    _board = out.board;
    _moves++;
    if (rules.isSolved(_board)) _board = rules.revealAll(_board);
    return PourEvent(
      move: Move(from, to),
      amount: out.amount,
      color: out.color,
      revealed: out.revealed,
      before: before,
      after: _board,
    );
  }

  /// Restores the previous board. Undo is free and unlimited, and it also
  /// gives back the move.
  bool undo() {
    if (_history.isEmpty) return false;
    _board = _history.removeLast();
    _moves = _moves > 0 ? _moves - 1 : 0;
    undoCount++;
    return true;
  }

  /// Back to the initial level layout; boosters become available again.
  void restart() {
    _board = level.board;
    _history.clear();
    _moves = 0;
    _moveLimit = level.moveLimit;
    boosters = BoosterState();
  }

  bool get canAddExtraBottle =>
      !boosters.extraBottleUsed && status == SessionStatus.playing;

  /// Adds one empty bottle (once per level). The bottle is added to every
  /// history snapshot too so undo never makes it vanish.
  bool addExtraBottle() {
    if (!canAddExtraBottle) return false;
    final cap = _board.bottles
        .map((b) => b.capacity)
        .reduce((a, b) => a > b ? a : b);
    final shape = _board.bottles.first.shape;
    final extra = Bottle(capacity: cap, shape: shape);
    _board = _board.appendBottle(extra);
    for (var i = 0; i < _history.length; i++) {
      _history[i] = _history[i].appendBottle(extra);
    }
    boosters.extraBottleUsed = true;
    return true;
  }

  bool get canAssist {
    if (boosters.assistUsed || status == SessionStatus.won) return false;
    return _board.bottles.any((b) => b.hasHidden) || _moveLimit != null;
  }

  /// Special challenge assistance: reveals all hidden colours, or on
  /// move-limited levels grants [assistMoveBonus] extra moves.
  AssistResult assist() {
    if (!canAssist) return AssistResult.unavailable;
    boosters.assistUsed = true;
    if (_board.bottles.any((b) => b.hasHidden)) {
      _board = rules.revealAll(_board);
      for (var i = 0; i < _history.length; i++) {
        _history[i] = rules.revealAll(_history[i]);
      }
      return AssistResult.revealedHidden;
    }
    _moveLimit = _moveLimit! + assistMoveBonus;
    return AssistResult.addedMoves;
  }

  // ---- persistence -------------------------------------------------------

  Map<String, Object?> toJson() => {
    'level': level.id,
    'board': _board.toJson(),
    'history': [
      for (final b in _history.skip(
        _history.length > 60 ? _history.length - 60 : 0,
      ))
        b.toJson(),
    ],
    'moves': _moves,
    'limit': _moveLimit,
    'boost': boosters.toJson(),
  };

  /// Restores a saved session. Returns null if the save does not belong to
  /// [level] or is inconsistent (e.g. levels were regenerated).
  static GameSession? fromJson(LevelConfig level, Map<String, Object?> j) {
    try {
      if (j['level'] != level.id) return null;
      final s = GameSession(level);
      final board = Board.fromJson(j['board'] as List<Object?>);
      // Conservation check: a valid save has exactly the level's colours.
      final a = board.colorCounts();
      final b = level.board.colorCounts();
      if (a.length != b.length || a.entries.any((e) => b[e.key] != e.value)) {
        return null;
      }
      s._board = board;
      s._history.addAll([
        for (final h in (j['history'] as List))
          Board.fromJson(h as List<Object?>),
      ]);
      s._moves = j['moves'] as int;
      s._moveLimit = j['limit'] as int?;
      s.boosters = BoosterState.fromJson((j['boost'] as Map).cast());
      return s;
    } catch (_) {
      return null;
    }
  }
}
