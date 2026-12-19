import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/game_module.dart';

/// Shared flow for two-player board games (Tic-Tac-Toe, Connect Four,
/// Reversi, Checkers, Chess): whose turn it is, computer moves, undo,
/// wins against the computer, saving and the end-of-game report.
///
/// Against the computer the human plays side 0. Subclasses own the rules:
/// they implement the abstract members and call [play] with a closure that
/// changes the position.
abstract class TwoPlayerSession<P> extends GameSession {
  TwoPlayerSession(super.launch) {
    final saved = launch.savedState;
    _wins = (saved?['wins'] as int?) ?? 0;
    final cur = saved?['current'];
    if (cur is Map &&
        cur['setup'] == _setup &&
        cur['difficulty'] == launch.difficulty.name) {
      final p = decode((cur['state'] as Map).cast<String, Object?>());
      if (p != null && !isOver(p)) {
        position = p;
        for (final h in (cur['history'] as List? ?? const [])) {
          if (h is Map) history.add(h.cast<String, Object?>());
        }
      }
    }
    position ??= create();
    _hud = ValueNotifier(_hudState());
    _actions = [
      GameAction(
        id: 'undo',
        label: 'Undo',
        icon: Icons.undo_rounded,
        onPressed: undo,
        enabled: history.isNotEmpty,
      ),
      ...extraActions(),
    ];
    // A saved game may resume on the computer's turn.
    scheduleMicrotask(_maybeAi);
  }

  P? position;
  P get p => position!;
  final List<Map<String, Object?>> history = [];
  late final ValueNotifier<HudState> _hud;
  late final List<GameAction> _actions;
  final ValueNotifier<int> revision = ValueNotifier(0);
  int _wins = 0;
  bool _finished = false;
  bool _disposed = false;

  /// True while the computer is choosing a move.
  bool thinking = false;
  Timer? _aiTimer;

  /// Same format the details screen reads to offer "Continue".
  String get _setup => launch.setupKey;

  // ---- rules, supplied by each game ----------------------------------------

  P create();
  P? decode(Map<String, Object?> json);
  Map<String, Object?> encode(P position);

  /// 0 or 1.
  int turnOf(P position);
  bool isOver(P position);

  /// 0 or 1, or null for a draw. Only read when [isOver].
  int? winnerOf(P position);

  /// The computer's move for the side to move, applied with [play].
  /// May be async (e.g. run in an isolate).
  Future<void> computerMove();

  /// Short name of each side ("X", "Red", "White"...).
  String sideName(int side);

  /// Extra line for the HUD (captured pieces, disc count...).
  String? statusLine() => null;

  List<GameAction> extraActions() => const [];

  // ---- flow ---------------------------------------------------------------

  bool get vsComputer => launch.vsComputer;
  bool isComputer(int side) => vsComputer && side == 1;

  /// The person at the device may act now.
  bool get canHumanMove =>
      !isPaused && !_finished && !thinking && !isComputer(turnOf(p));

  HudState _hudState() {
    final turn = turnOf(p);
    final title = isOver(p)
        ? 'Game over'
        : thinking
        ? 'Computer is thinking…'
        : vsComputer
        ? (turn == 0 ? 'Your turn (${sideName(0)})' : "Computer's turn")
        : '${sideName(turn)} to move';
    final extra = statusLine();
    return HudState(
      title: title,
      score: vsComputer ? _wins : null,
      detail: extra,
    );
  }

  @protected
  void refresh() {
    if (_disposed) return;
    _hud.value = _hudState();
    _actions.first.enabled.value =
        history.isNotEmpty && !thinking && !_finished;
    revision.value++;
  }

  @protected
  void haptic(Future<void> Function() f) {
    launch.feel(f);
  }

  /// Records the current position for undo, runs [change], then moves on.
  @protected
  void play(void Function() change) {
    if (_finished || _disposed) return;
    history.add(encode(p));
    if (history.length > 400) history.removeAt(0);
    change();
    haptic(HapticFeedback.selectionClick);
    _afterMove();
  }

  void _afterMove() {
    refresh();
    if (isOver(p)) {
      _finish();
      return;
    }
    emit(SaveRequested(_save()));
    _maybeAi();
  }

  void _maybeAi() {
    if (_disposed || _finished || isPaused || isOver(p)) return;
    if (!isComputer(turnOf(p)) || thinking) return;
    thinking = true;
    refresh();
    _aiTimer?.cancel();
    // A short pause so the human sees their own move land first.
    _aiTimer = Timer(const Duration(milliseconds: 420), () async {
      if (_disposed) return;
      if (isPaused) {
        thinking = false;
        refresh();
        return;
      }
      await computerMove();
      if (_disposed) return;
      thinking = false;
      refresh();
      // An extra turn (a closed box, a seed in the store) is the computer's
      // again.
      _maybeAi();
    });
  }

  void _finish() {
    _finished = true;
    final w = winnerOf(p);
    final humanWon = vsComputer && w == 0;
    if (humanWon) {
      _wins++;
      emit(ScoreUpdated(_wins));
    }
    haptic(HapticFeedback.heavyImpact);
    emit(SaveRequested(_save()));
    final title = w == null
        ? "It's a draw"
        : vsComputer
        ? (w == 0 ? 'You win!' : 'Computer wins')
        : '${sideName(w)} wins!';
    emit(
      GameCompleted(
        won: w == null ? false : (!vsComputer || w == 0),
        score: _wins,
        title: title,
        message:
            endMessage(w) ??
            (vsComputer ? 'Wins against the computer: $_wins' : null),
      ),
    );
    refresh();
  }

  /// Optional extra text for the end-of-game dialog.
  String? endMessage(int? winner) => null;

  /// Takes back the last move of the person at the device (and the
  /// computer's reply).
  void undo() {
    if (history.isEmpty || thinking || _finished || isPaused) return;
    _aiTimer?.cancel();
    do {
      position = decode(history.removeLast());
    } while (history.isNotEmpty && isComputer(turnOf(p)));
    haptic(HapticFeedback.selectionClick);
    onPositionReplaced();
    refresh();
    emit(SaveRequested(_save()));
    _maybeAi();
  }

  /// Called when undo or restart swap the position (clear selections).
  @protected
  void onPositionReplaced() {}

  @override
  void restart() {
    _aiTimer?.cancel();
    thinking = false;
    _finished = false;
    history.clear();
    position = create();
    onPositionReplaced();
    refresh();
    emit(SaveRequested(_save()));
    _maybeAi();
  }

  @override
  void resume() {
    super.resume();
    _maybeAi();
  }

  Map<String, dynamic> _save() => {
    'wins': _wins,
    if (!_finished && !isOver(p))
      'current': {
        'difficulty': launch.difficulty.name,
        'setup': _setup,
        'state': encode(p),
        'history': history.length > 60
            ? history.sublist(history.length - 60)
            : history,
      },
  };

  @override
  Map<String, dynamic>? saveState() => _save();

  @override
  ValueListenable<HudState> get hud => _hud;

  @override
  List<GameAction> get actions => _actions;

  @override
  void dispose() {
    _disposed = true;
    _aiTimer?.cancel();
    _hud.dispose();
    revision.dispose();
    super.dispose();
  }
}
