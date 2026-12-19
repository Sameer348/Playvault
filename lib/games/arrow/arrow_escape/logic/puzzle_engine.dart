// Ported from arrow_escape_puzzle (same author). Pure Dart.
/// The rules of one level: taps, lives, undo, restart, hints, pause.
///
/// Pure Dart and fully synchronous. The UI drives animations and then calls
/// [PuzzleEngine.settle] so that input stays locked while an arrow moves.
library;

import 'arrow_model.dart';
import 'game_state.dart';
import 'level_model.dart';
import 'collision_detector.dart';
import 'move_validator.dart';
import 'puzzle_solver.dart';

class PuzzleEngine {
  PuzzleEngine(this.level, {this.maxLives = 3})
    : _detector = CollisionDetector(level.width, level.height),
      _byId = {for (final a in level.arrows) a.id: a} {
    _validator = MoveValidator(_detector);
    restart();
  }

  final LevelModel level;
  final int maxLives;

  final CollisionDetector _detector;
  late final MoveValidator _validator;
  final Map<int, ArrowModel> _byId;

  final Set<int> _active = {};
  final List<List<int>> _undoStack = [];
  GamePhase _phase = GamePhase.ready;
  GamePhase _phaseBeforePause = GamePhase.ready;
  GamePhase? _afterSettle;

  int _lives = 0;
  int _moves = 0;
  int _hintsUsed = 0;
  int _undosUsed = 0;

  GamePhase get phase => _phase;
  int get lives => _lives;
  int get moves => _moves;
  int get hintsUsed => _hintsUsed;
  int get undosUsed => _undosUsed;
  int get totalArrows => level.arrows.length;
  int get remainingArrows => _active.length;
  int get removedArrows => totalArrows - remainingArrows;
  bool get canUndo => _undoStack.isNotEmpty && _phase == GamePhase.ready;
  bool get isFinished =>
      _phase == GamePhase.completed || _phase == GamePhase.failed;

  bool isActive(int arrowId) => _active.contains(arrowId);
  ArrowModel? arrowById(int id) => _byId[id];

  /// Active arrows in level order.
  List<ArrowModel> get activeArrows => [
    for (final a in level.arrows)
      if (_active.contains(a.id)) a,
  ];

  /// Active arrow at [cell], if any.
  int? arrowAt(GridPos cell) => _detector.occupantAt(cell);

  /// Restores the original configuration, full lives and empty history.
  void restart() {
    _detector.clear();
    _active
      ..clear()
      ..addAll(level.arrows.map((a) => a.id));
    for (final a in level.arrows) {
      _detector.place(a);
    }
    _undoStack.clear();
    _lives = maxLives;
    _moves = 0;
    _hintsUsed = 0;
    _undosUsed = 0;
    _afterSettle = null;
    _phase = level.arrows.isEmpty ? GamePhase.completed : GamePhase.ready;
  }

  /// Handles a tap on [arrowId].
  MoveResult tap(int arrowId) {
    if (_phase == GamePhase.moving || _phase == GamePhase.blocked) {
      return MoveRejected(arrowId, RejectReason.busy);
    }
    if (_phase != GamePhase.ready) {
      return MoveRejected(arrowId, RejectReason.notPlaying);
    }
    final arrow = _byId[arrowId];
    if (arrow == null) return MoveRejected(arrowId, RejectReason.unknownArrow);
    if (!_active.contains(arrowId)) {
      return MoveRejected(arrowId, RejectReason.alreadyRemoved);
    }

    _phase = GamePhase.selecting;
    final scan = _validator.check(arrow);
    _moves++;

    if (scan.isClear) {
      _undoStack.add(_active.toList());
      _active.remove(arrowId);
      _detector.remove(arrow);
      final cleared = _active.isEmpty;
      _phase = GamePhase.moving;
      _afterSettle = cleared ? GamePhase.completed : GamePhase.ready;
      return MoveEscaped(
        arrowId,
        distance: scan.pathLength,
        levelCleared: cleared,
      );
    }

    _lives = (_lives - 1).clamp(0, maxLives);
    _phase = GamePhase.blocked;
    _afterSettle = _lives == 0 ? GamePhase.failed : GamePhase.ready;
    return MoveBlocked(
      arrowId,
      blockerId: scan.blockerId!,
      freeSteps: scan.freeSteps,
      livesLeft: _lives,
    );
  }

  /// Ends the current move animation and unlocks input.
  void settle() {
    if (_afterSettle == null) return;
    if (_phase == GamePhase.paused) {
      _phaseBeforePause = _afterSettle!;
    } else {
      _phase = _afterSettle!;
    }
    _afterSettle = null;
  }

  /// Restores the arrangement before the last successful escape.
  /// Lives are not restored (undo cannot be used to recover from mistakes).
  bool undo() {
    if (!canUndo) return false;
    final previous = _undoStack.removeLast();
    for (final id in previous) {
      if (_active.add(id)) _detector.place(_byId[id]!);
    }
    _undosUsed++;
    _phase = GamePhase.ready;
    return true;
  }

  /// Returns a free arrow to highlight (does not remove it).
  int? hint() {
    if (_phase != GamePhase.ready) return null;
    final id = PuzzleSolver.bestHint(level.width, level.height, activeArrows);
    if (id != null) _hintsUsed++;
    return id;
  }

  void pause() {
    if (_phase == GamePhase.paused || isFinished) return;
    _phaseBeforePause = _phase;
    _phase = GamePhase.paused;
  }

  void resume() {
    if (_phase != GamePhase.paused) return;
    _phase = _phaseBeforePause;
  }

  EngineSnapshot snapshot() => EngineSnapshot(
    levelId: level.id,
    removed: [
      for (final a in level.arrows)
        if (!_active.contains(a.id)) a.id,
    ],
    lives: _lives,
    moves: _moves,
    hintsUsed: _hintsUsed,
    undosUsed: _undosUsed,
  );

  /// Restores a saved in-progress game. Returns false if it does not fit.
  bool restore(EngineSnapshot s) {
    if (s.levelId != level.id ||
        s.lives < 1 ||
        s.lives > maxLives ||
        s.moves < 0 ||
        s.removed.any((id) => !_byId.containsKey(id)) ||
        s.removed.length >= totalArrows) {
      return false;
    }
    restart();
    for (final id in s.removed) {
      if (_active.remove(id)) _detector.remove(_byId[id]!);
    }
    // A position that is not solvable cannot come from real play.
    if (PuzzleSolver.solve(level.width, level.height, activeArrows) == null) {
      restart();
      return false;
    }
    _lives = s.lives;
    _moves = s.moves;
    _hintsUsed = s.hintsUsed;
    _undosUsed = s.undosUsed;
    return true;
  }
}
