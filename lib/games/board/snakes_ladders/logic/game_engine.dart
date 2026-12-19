// Ported from hiss_and_climb (same author). Pure Dart.
import 'board_cell.dart';
import 'game_settings.dart';
import 'game_state.dart';
import 'player.dart';
import 'dice_engine.dart';

enum SegmentKind { walk, ladder, snake, boost }

/// One animated piece of a move. [path] excludes [from]: a walk lists every
/// square hopped onto; a ladder/snake/boost lists only its destination.
class MoveSegment {
  const MoveSegment(this.kind, this.from, this.path);
  final SegmentKind kind;
  final int from;
  final List<int> path;
  int get to => path.isEmpty ? from : path.last;

  @override
  String toString() => '$kind($from->$path)';
}

enum MoveEvent {
  ladder,
  snake,
  shieldBlocked,
  overshoot,
  bounced,
  extraRollSquare,
  boost,
  skipSquare,
  shieldGained,
  luckyStarGained,
  rolledSix,
  won,
}

/// What a roll does to a player, computed without changing any state.
class MoveOutcome {
  MoveOutcome(this.start);
  final int start;
  final segments = <MoveSegment>[];
  final events = <MoveEvent>[];
  int finalPos = 0;
  bool usedShield = false;
  bool gainShield = false;
  bool gainStar = false;
  bool skipNext = false;
  bool extraRoll = false;

  bool get hitSnake => events.contains(MoveEvent.snake);
  bool get won => events.contains(MoveEvent.won);
}

class TurnResult {
  TurnResult({
    required this.player,
    required this.roll,
    this.outcome,
    this.needsDecision = false,
    this.extraTurn = false,
    this.nextPlayer = 0,
    this.skipped = const [],
  });

  final int player;
  final int roll;
  final MoveOutcome? outcome;

  /// Action Mode: the player holds a lucky star and must keep or re-roll.
  final bool needsDecision;
  final bool extraTurn;
  final int nextPlayer;

  /// Players whose turn was skipped while passing the turn on.
  final List<int> skipped;

  bool get won => outcome?.won ?? false;
}

/// The single authority on game rules. The UI calls [roll], [decide] and
/// [restart]; it never edits [GameState] directly.
class GameEngine {
  GameEngine({
    required List<PlayerSpec> players,
    this.rules = const GameRules(),
    this.board = BoardLayout.standard,
    DiceEngine? dice,
  }) : dice = dice ?? SecureDice(),
       _specs = List.unmodifiable(players),
       state = GameState(
         players: players.map(PlayerState.new).toList(),
         rules: rules,
       );

  GameEngine.resume(
    GameState saved, {
    this.board = BoardLayout.standard,
    DiceEngine? dice,
  }) : dice = dice ?? SecureDice(),
       rules = saved.rules,
       _specs = List.unmodifiable(saved.players.map((p) => p.spec)),
       state = saved {
    // A save made mid-decision resumes as a fresh roll (nothing was moved).
    if (state.phase == TurnPhase.awaitingDecision) {
      state.phase = TurnPhase.awaitingRoll;
      state.pendingRoll = null;
    }
  }

  final GameRules rules;
  final BoardLayout board;
  final DiceEngine dice;
  final List<PlayerSpec> _specs;
  GameState state;

  /// Rolls for the current player. [forced] injects a value (tests / AI
  /// replays); otherwise the [dice] engine decides.
  TurnResult roll([int? forced]) {
    if (state.phase != TurnPhase.awaitingRoll) {
      throw StateError('roll() called during ${state.phase}');
    }
    final value = forced ?? dice.roll();
    _checkDie(value);
    final p = state.currentPlayer;
    p.rolls++;
    if (value == 6) p.sixesRolled++;
    state.lastRoll = value;

    if (rules.isAction && p.rerolls > 0) {
      state.phase = TurnPhase.awaitingDecision;
      state.pendingRoll = value;
      return TurnResult(
        player: state.current,
        roll: value,
        needsDecision: true,
        nextPlayer: state.current,
      );
    }
    return _apply(value);
  }

  /// Keeps the pending roll, or spends a lucky star to roll again.
  TurnResult decide({required bool reroll, int? forced}) {
    if (state.phase != TurnPhase.awaitingDecision) {
      throw StateError('decide() called during ${state.phase}');
    }
    var value = state.pendingRoll!;
    if (reroll) {
      final p = state.currentPlayer;
      p.rerolls--;
      value = forced ?? dice.roll();
      _checkDie(value);
      p.rolls++;
      if (value == 6) p.sixesRolled++;
      state.lastRoll = value;
    }
    state.pendingRoll = null;
    state.phase = TurnPhase.awaitingRoll;
    return _apply(value);
  }

  /// Starts the same line-up again from square 0.
  void restart() {
    state = GameState(
      players: _specs.map(PlayerState.new).toList(),
      rules: rules,
    );
  }

  /// Where [value] would take [player], without changing anything.
  MoveOutcome preview(PlayerState player, int value) {
    _checkDie(value);
    final o = MoveOutcome(player.position);
    var pos = player.position;
    var target = pos + value;
    var shields = player.shields;

    if (value == 6) o.events.add(MoveEvent.rolledSix);

    if (target > BoardLayout.lastCell) {
      if (rules.overshoot == OvershootRule.stay) {
        o.events.add(MoveEvent.overshoot);
        o.finalPos = pos;
        return o;
      }
      final back = target - BoardLayout.lastCell;
      final path = [for (var c = pos + 1; c <= BoardLayout.lastCell; c++) c];
      for (var i = 1; i <= back; i++) {
        path.add(BoardLayout.lastCell - i);
      }
      o.segments.add(MoveSegment(SegmentKind.walk, pos, path));
      o.events.add(MoveEvent.bounced);
      target = path.last;
    } else {
      o.segments.add(
        MoveSegment(SegmentKind.walk, pos, [
          for (var c = pos + 1; c <= target; c++) c,
        ]),
      );
    }
    pos = target;

    // Snakes and ladders first; endpoints never hold bonus squares.
    bool jump() {
      final ladder = board.ladderAt(pos);
      if (ladder != null) {
        o.segments.add(MoveSegment(SegmentKind.ladder, pos, [ladder.top]));
        o.events.add(MoveEvent.ladder);
        pos = ladder.top;
        return true;
      }
      final snake = board.snakeAt(pos);
      if (snake != null) {
        if (rules.isAction && shields > 0) {
          shields--;
          o.usedShield = true;
          o.events.add(MoveEvent.shieldBlocked);
          return true;
        }
        o.segments.add(MoveSegment(SegmentKind.snake, pos, [snake.tail]));
        o.events.add(MoveEvent.snake);
        pos = snake.tail;
        return true;
      }
      return false;
    }

    if (!jump() && rules.isAction) {
      switch (board.specials[pos]) {
        case SquareEffect.extraRoll:
          o.extraRoll = true;
          o.events.add(MoveEvent.extraRollSquare);
        case SquareEffect.boost:
          final to = (pos + 3).clamp(0, BoardLayout.lastCell);
          o.segments.add(
            MoveSegment(SegmentKind.boost, pos, [
              for (var c = pos + 1; c <= to; c++) c,
            ]),
          );
          o.events.add(MoveEvent.boost);
          pos = to;
          jump();
        case SquareEffect.skip:
          o.skipNext = true;
          o.events.add(MoveEvent.skipSquare);
        case SquareEffect.shield:
          o.gainShield = true;
          o.events.add(MoveEvent.shieldGained);
        case SquareEffect.luckyStar:
          o.gainStar = true;
          o.events.add(MoveEvent.luckyStarGained);
        case null:
          break;
      }
    }

    o.finalPos = pos;
    if (pos == BoardLayout.lastCell) o.events.add(MoveEvent.won);
    return o;
  }

  TurnResult _apply(int value) {
    final idx = state.current;
    final p = state.currentPlayer;
    final o = preview(p, value);

    p.position = o.finalPos;
    if (o.usedShield) p.shields--;
    if (o.gainShield) p.shields = (p.shields + 1).clamp(0, 2);
    if (o.gainStar) p.rerolls = (p.rerolls + 1).clamp(0, 2);
    if (o.skipNext) p.skipNext = true;
    if (o.events.contains(MoveEvent.ladder)) p.laddersClimbed++;
    if (o.hitSnake) p.snakesHit++;

    if (o.won) {
      state.winner = idx;
      state.phase = TurnPhase.finished;
      return TurnResult(player: idx, roll: value, outcome: o, nextPlayer: idx);
    }

    final extra = o.extraRoll || (rules.extraTurnOnSix && value == 6);
    if (extra) {
      return TurnResult(
        player: idx,
        roll: value,
        outcome: o,
        extraTurn: true,
        nextPlayer: idx,
      );
    }
    final skipped = _advance();
    return TurnResult(
      player: idx,
      roll: value,
      outcome: o,
      nextPlayer: state.current,
      skipped: skipped,
    );
  }

  /// Passes the turn on, consuming any pending "skip next turn" flags.
  List<int> _advance() {
    final skipped = <int>[];
    final n = state.players.length;
    var next = (state.current + 1) % n;
    // Each skip flag is consumed once, so this terminates within n steps.
    for (var guard = 0; guard < n && state.players[next].skipNext; guard++) {
      state.players[next].skipNext = false;
      skipped.add(next);
      next = (next + 1) % n;
    }
    state.current = next;
    state.turn++;
    return skipped;
  }

  static void _checkDie(int v) {
    if (v < 1 || v > 6) throw ArgumentError.value(v, 'dice', 'must be 1..6');
  }
}
