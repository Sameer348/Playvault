import '../models/board.dart';
import '../models/bottle.dart';

/// Why a pour was accepted or rejected. Used for player feedback.
enum PourCheck {
  ok,
  sameBottle,
  sourceEmpty,
  sourceLocked,
  sourceHidden,
  destinationFull,
  colorMismatch,
  tintMismatch,
}

/// Result of applying a pour.
class PourOutcome {
  const PourOutcome({
    required this.board,
    required this.amount,
    required this.color,
    required this.revealed,
  });

  final Board board;

  /// Number of units that moved.
  final int amount;
  final int color;

  /// True when a hidden layer in the source was revealed by this pour.
  final bool revealed;
}

/// The complete rule set of the puzzle. Pure and deterministic – shared by
/// the gameplay controller, the solver and the level generator so they can
/// never disagree about what a legal move is.
class Rules {
  Rules(this.unitsPerColor);

  /// Builds the rule set for a board (colour totals never change in play).
  factory Rules.forBoard(Board board) => Rules(board.colorCounts());

  /// Total units of each colour on the board.
  final Map<int, int> unitsPerColor;

  /// A bottle is complete when it holds every unit of a single colour and
  /// nothing is hidden. Complete bottles are sealed and cannot be poured from.
  bool isComplete(Bottle b) {
    if (b.layers.isEmpty || b.hasHidden || !b.isUniform) return false;
    return b.layers.length == unitsPerColor[b.layers.first.color];
  }

  PourCheck check(Board board, int from, int to) {
    if (from == to) return PourCheck.sameBottle;
    final src = board[from];
    final dst = board[to];
    if (src.isEmpty) return PourCheck.sourceEmpty;
    if (isComplete(src)) return PourCheck.sourceLocked;
    final top = src.top!;
    if (top.hidden) return PourCheck.sourceHidden;
    if (dst.isFull) return PourCheck.destinationFull;
    if (dst.tint != null && dst.tint != top.color) {
      return PourCheck.tintMismatch;
    }
    if (!dst.isEmpty && dst.top!.color != top.color) {
      return PourCheck.colorMismatch;
    }
    return PourCheck.ok;
  }

  bool canPour(Board board, int from, int to) =>
      check(board, from, to) == PourCheck.ok;

  /// How many units a legal pour moves: the whole contiguous top run,
  /// limited by the free space in the destination. 0 if illegal.
  int pourAmount(Board board, int from, int to) {
    if (!canPour(board, from, to)) return 0;
    final run = board[from].topRun;
    final space = board[to].freeSpace;
    return run < space ? run : space;
  }

  /// Applies a legal pour. Throws [StateError] on an illegal one so bugs
  /// surface immediately instead of corrupting game state.
  PourOutcome apply(Board board, int from, int to) {
    final result = check(board, from, to);
    if (result != PourCheck.ok) {
      throw StateError('Illegal pour $from→$to: $result');
    }
    final src = board[from];
    final dst = board[to];
    final amount = pourAmount(board, from, to);
    final color = src.top!.color;

    final srcLayers = src.layers.sublist(0, src.layers.length - amount);
    var revealed = false;
    if (srcLayers.isNotEmpty && srcLayers.last.hidden) {
      srcLayers[srcLayers.length - 1] = srcLayers.last.revealed();
      revealed = true;
    }
    final dstLayers = [
      ...dst.layers,
      for (var i = 0; i < amount; i++) Layer(color),
    ];
    return PourOutcome(
      board: board.replace({
        from: src.copyWith(layers: srcLayers),
        to: dst.copyWith(layers: dstLayers),
      }),
      amount: amount,
      color: color,
      revealed: revealed,
    );
  }

  /// Every legal move from [board].
  List<Move> legalMoves(Board board) {
    final moves = <Move>[];
    for (var f = 0; f < board.length; f++) {
      for (var t = 0; t < board.length; t++) {
        if (canPour(board, f, t)) moves.add(Move(f, t));
      }
    }
    return moves;
  }

  /// The puzzle is solved when every non-empty bottle is complete.
  bool isSolved(Board board) {
    for (final b in board.bottles) {
      if (b.isEmpty) continue;
      if (!b.isUniform) return false;
      if (b.layers.length != unitsPerColor[b.layers.first.color]) return false;
    }
    return true;
  }

  /// Reveals every hidden layer (used on victory and by the Assist booster).
  Board revealAll(Board board) => Board([
    for (final b in board.bottles)
      b.hasHidden
          ? b.copyWith(layers: [for (final l in b.layers) l.revealed()])
          : b,
  ]);
}
