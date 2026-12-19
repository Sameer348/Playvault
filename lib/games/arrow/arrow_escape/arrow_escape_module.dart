import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';
import '../../../core/game_module.dart';
import 'logic/arrow_model.dart';
import 'logic/game_state.dart';
import 'logic/level_generator.dart';
import 'logic/level_model.dart';
import 'logic/puzzle_engine.dart';
import 'logic/world_model.dart';

/// Arrow Escape, ported from the standalone arrow_escape_puzzle app.
/// The rules engine, solver and generator are reused unchanged; only the
/// presentation is rebuilt on the platform's design system.
class ArrowEscapeModule extends GameModule {
  const ArrowEscapeModule();

  @override
  GameMeta get meta => const GameMeta(
    id: 'arrow_escape',
    name: 'Arrow Escape',
    tagline: 'Clear the board one arrow at a time',
    description:
        'Each arrow slides straight ahead when tapped. If another arrow is '
        'in the way it bumps back and you lose a heart. Work out the right '
        'order to send every arrow off the board. 1000 handcrafted-by-'
        'algorithm levels, each one guaranteed solvable.',
    category: GameCategory.arrow,
    icon: Icons.north_east_rounded,
    accent: Color(0xFFE6B85C),
    scoreLabel: 'Best level',
    instructions: [
      'Tap an arrow to slide it out in the direction it points.',
      'Blocked arrows bounce back and cost a heart. You have three.',
      'Clear every arrow to finish the level.',
      'Easy starts at level 1, Medium at 301, Hard at 601.',
    ],
  );

  @override
  GameSession createSession(GameLaunch launch) => ArrowEscapeSession(launch);
}

int _startLevel(Difficulty d) => switch (d) {
  Difficulty.easy => 1,
  Difficulty.medium => 301,
  Difficulty.hard => 601,
};

class ArrowEscapeSession extends GameSession {
  ArrowEscapeSession(super.launch) {
    final saved = launch.savedState;
    final next = saved?['next'];
    if (next is Map) {
      for (final e in next.entries) {
        if (e.key is String && e.value is int) {
          _next[e.key as String] = e.value as int;
        }
      }
    }
    final d = launch.difficulty.name;
    _levelId = (_next[d] ?? _startLevel(launch.difficulty)).clamp(
      1,
      kTotalLevels,
    );
    _engine = PuzzleEngine(LevelGenerator.generateCampaignLevel(_levelId));
    final cur = saved?['current'];
    if (cur is Map && cur['difficulty'] == d) {
      final snap = EngineSnapshot.tryParse(cur['snapshot']);
      if (snap != null) _engine.restore(snap);
    }
    _hud = ValueNotifier(_hudState());
    _actions = [
      GameAction(
        id: 'undo',
        label: 'Undo',
        icon: Icons.undo_rounded,
        onPressed: _undo,
        enabled: _engine.canUndo,
      ),
      GameAction(
        id: 'hint',
        label: 'Hint',
        icon: Icons.lightbulb_outline_rounded,
        onPressed: _hint,
      ),
    ];
  }

  final Map<String, int> _next = {};
  late int _levelId;
  late PuzzleEngine _engine;
  late final ValueNotifier<HudState> _hud;
  late final List<GameAction> _actions;

  /// Bumped on every visual change so the board repaints.
  final ValueNotifier<int> revision = ValueNotifier(0);

  /// Arrow to highlight after a hint (null = none).
  final ValueNotifier<int?> hintArrow = ValueNotifier(null);

  /// Board listens to this to start escape / bump animations.
  final ValueNotifier<MoveResult?> lastMove = ValueNotifier(null);

  PuzzleEngine get engine => _engine;
  LevelModel get level => _engine.level;

  @override
  ValueListenable<HudState> get hud => _hud;
  @override
  List<GameAction> get actions => _actions;

  HudState _hudState() => HudState(
    title: 'Level $_levelId',
    detail:
        '${_engine.remainingArrows} arrows left  ·  '
        '${'♥' * _engine.lives}${'♡' * (_engine.maxLives - _engine.lives)}',
  );

  void _refresh() {
    _hud.value = _hudState();
    _actions[0].enabled.value = _engine.canUndo;
    revision.value++;
  }

  void _haptic(Future<void> Function() f) {
    launch.feel(f);
  }

  /// Called by the board when the player taps an arrow.
  void tapArrow(int id) {
    if (isPaused) return;
    final r = _engine.tap(id);
    if (r is MoveRejected) return;
    hintArrow.value = null;
    lastMove.value = r;
    _haptic(
      r is MoveBlocked
          ? HapticFeedback.heavyImpact
          : HapticFeedback.lightImpact,
    );
    _refresh();
  }

  /// Called by the board when the escape / bump animation has finished.
  void settle() {
    _engine.settle();
    lastMove.value = null;
    _refresh();
    switch (_engine.phase) {
      case GamePhase.completed:
        final cleared = _levelId;
        _next[launch.difficulty.name] = math.min(cleared + 1, kTotalLevels);
        emit(ScoreUpdated(cleared));
        emit(SaveRequested(_save(includeCurrent: false)));
        final stars =
            _engine.lives == _engine.maxLives && _engine.hintsUsed == 0
            ? 3
            : (_engine.lives >= 2 ? 2 : 1);
        emit(
          GameCompleted(
            won: true,
            score: cleared,
            title: 'Level $cleared cleared',
            message:
                '${'★' * stars}${'☆' * (3 - stars)}  ·  ${_engine.moves} taps',
            canContinue: true,
          ),
        );
      case GamePhase.failed:
        emit(SaveRequested(_save(includeCurrent: false)));
        emit(
          GameCompleted(
            won: false,
            score: 0,
            title: 'Out of hearts',
            message: 'Level $_levelId — try a different order.',
          ),
        );
      default:
        emit(SaveRequested(_save()));
    }
  }

  void _undo() {
    if (isPaused || !_engine.undo()) return;
    hintArrow.value = null;
    _haptic(HapticFeedback.selectionClick);
    _refresh();
    emit(SaveRequested(_save()));
  }

  void _hint() {
    if (isPaused) return;
    final id = _engine.hint();
    if (id == null) {
      emit(const GameNotice('No arrow can escape right now. Try Undo.'));
      return;
    }
    hintArrow.value = id;
    _refresh();
  }

  void _load(int levelId) {
    _levelId = levelId;
    _engine = PuzzleEngine(LevelGenerator.generateCampaignLevel(levelId));
    hintArrow.value = null;
    lastMove.value = null;
    _refresh();
    emit(SaveRequested(_save()));
  }

  @override
  void restart() => _load(_levelId);

  @override
  void nextRound() => _load(_next[launch.difficulty.name] ?? _levelId);

  @override
  void pause() {
    super.pause();
    _engine.pause();
  }

  @override
  void resume() {
    super.resume();
    _engine.resume();
  }

  Map<String, dynamic> _save({bool includeCurrent = true}) => {
    'next': _next,
    if (includeCurrent && !_engine.isFinished && _engine.removedArrows > 0)
      'current': {
        'difficulty': launch.difficulty.name,
        'snapshot': _engine.snapshot().toJson(),
      },
  };

  @override
  Map<String, dynamic>? saveState() {
    // Persist the level pointer so "Continue" resumes this level
    // (unless it was just cleared: then the pointer already moved on).
    if (_engine.phase != GamePhase.completed) {
      _next[launch.difficulty.name] = _levelId;
    }
    return _save();
  }

  @override
  Widget buildView(BuildContext context) => ArrowBoard(session: this);

  @override
  void dispose() {
    _hud.dispose();
    revision.dispose();
    hintArrow.dispose();
    lastMove.dispose();
    super.dispose();
  }
}

// ---------------------------------------------------------------- board view

List<Color> get _arrowColors => <Color>[
  AppColors.text,
  AppColors.gold,
  AppColors.emerald,
  Color(0xFF7FB7E6),
  Color(0xFFE59A84),
];

class ArrowBoard extends StatefulWidget {
  const ArrowBoard({super.key, required this.session});
  final ArrowEscapeSession session;
  @override
  State<ArrowBoard> createState() => _ArrowBoardState();
}

class _ArrowBoardState extends State<ArrowBoard> with TickerProviderStateMixin {
  late final AnimationController _move = AnimationController(vsync: this);
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);
  MoveResult? _anim;
  ArrowModel? _animArrow;

  ArrowEscapeSession get s => widget.session;

  @override
  void initState() {
    super.initState();
    s.lastMove.addListener(_onMove);
    _move.addStatusListener((st) {
      if (st == AnimationStatus.completed) {
        setState(() {
          _anim = null;
          _animArrow = null;
        });
        s.settle();
      }
    });
  }

  void _onMove() {
    final r = s.lastMove.value;
    if (r == null || r is MoveRejected) return;
    _anim = r;
    _animArrow = s.engine.arrowById(r.arrowId);
    _move.duration = Duration(
      milliseconds: r is MoveEscaped ? 260 + r.distance * 25 : 380,
    );
    _move.forward(from: 0);
  }

  @override
  void dispose() {
    s.lastMove.removeListener(_onMove);
    _move.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final level = s.level;
        const pad = 16.0;
        final cell = math
            .min(
              (c.maxWidth - pad * 2) / level.width,
              (c.maxHeight - pad * 2) / level.height,
            )
            .clamp(8.0, 72.0);
        final boardSize = Size(cell * level.width, cell * level.height);
        return Center(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) {
              if (_anim != null) return;
              final p = d.localPosition;
              final id = s.engine.arrowAt(
                GridPos((p.dx / cell).floor(), (p.dy / cell).floor()),
              );
              if (id != null) s.tapArrow(id);
            },
            child: Semantics(
              label: 'Arrow board, ${s.engine.remainingArrows} arrows left',
              child: AnimatedBuilder(
                animation: Listenable.merge([
                  _move,
                  _pulse,
                  s.revision,
                  s.hintArrow,
                ]),
                builder: (context, _) => CustomPaint(
                  size: boardSize,
                  painter: _BoardPainter(
                    level: level,
                    active: s.engine.activeArrows,
                    cell: cell,
                    anim: _anim,
                    animArrow: _animArrow,
                    t: _move.value,
                    hint: s.hintArrow.value,
                    pulse: _pulse.value,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BoardPainter extends CustomPainter {
  _BoardPainter({
    required this.level,
    required this.active,
    required this.cell,
    required this.anim,
    required this.animArrow,
    required this.t,
    required this.hint,
    required this.pulse,
  });

  final LevelModel level;
  final List<ArrowModel> active;
  final double cell;
  final MoveResult? anim;
  final ArrowModel? animArrow;
  final double t;
  final int? hint;
  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    // Board plate + dots.
    final board = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(cell * 0.3),
    );
    canvas.drawRRect(
      board.inflate(cell * 0.18),
      Paint()..color = AppColors.surface,
    );
    final dot = Paint()..color = AppColors.card;
    for (var y = 0; y < level.height; y++) {
      for (var x = 0; x < level.width; x++) {
        canvas.drawCircle(
          Offset((x + 0.5) * cell, (y + 0.5) * cell),
          cell * 0.08,
          dot,
        );
      }
    }

    for (final a in active) {
      if (anim is MoveBlocked && a.id == anim!.arrowId) continue;
      _drawArrow(canvas, a, 0, 1, a.id == hint);
    }

    final m = anim, a = animArrow;
    if (m != null && a != null) {
      if (m is MoveEscaped) {
        final e = Curves.easeIn.transform(t);
        final dist = (m.distance + a.length + 1) * e;
        canvas.save();
        canvas.clipRect((Offset.zero & size).inflate(cell * 0.18));
        _drawArrow(canvas, a, dist, 1 - e * 0.6, false);
        canvas.restore();
      } else if (m is MoveBlocked) {
        // Slide up to the blocker, bump, and return.
        final bump = m.freeSteps + 0.25;
        final k = t < 0.45
            ? Curves.easeOut.transform(t / 0.45)
            : 1 - Curves.easeInOut.transform((t - 0.45) / 0.55);
        _drawArrow(canvas, a, bump * k, 1, false, error: true);
      }
    }
  }

  void _drawArrow(
    Canvas canvas,
    ArrowModel a,
    double offset,
    double opacity,
    bool hinted, {
    bool error = false,
  }) {
    final dir = Offset(a.direction.dx.toDouble(), a.direction.dy.toDouble());
    final perp = Offset(-dir.dy, dir.dx);
    Offset center(GridPos p) => Offset((p.x + 0.5) * cell, (p.y + 0.5) * cell);
    final shift = dir * (offset * cell);
    final head = center(a.head) + shift;
    final tail = center(a.tail) + shift;
    final color =
        (error ? AppColors.error : _arrowColors[a.id % _arrowColors.length])
            .withValues(alpha: opacity.clamp(0, 1));

    if (hinted) {
      canvas.drawLine(
        tail - dir * (cell * 0.3),
        head + dir * (cell * 0.35),
        Paint()
          ..color = AppColors.emerald.withValues(alpha: 0.25 + 0.35 * pulse)
          ..strokeWidth = cell * 0.7
          ..strokeCap = StrokeCap.round,
      );
    }

    canvas.drawLine(
      tail - dir * (cell * 0.28),
      head - dir * (cell * 0.05),
      Paint()
        ..color = color
        ..strokeWidth = cell * 0.2
        ..strokeCap = StrokeCap.round,
    );
    final tip = head + dir * (cell * 0.38);
    final base = head - dir * (cell * 0.08);
    final hw = cell * 0.3;
    canvas.drawPath(
      Path()
        ..moveTo(tip.dx, tip.dy)
        ..lineTo(base.dx + perp.dx * hw, base.dy + perp.dy * hw)
        ..lineTo(base.dx - perp.dx * hw, base.dy - perp.dy * hw)
        ..close(),
      Paint()
        ..color = color
        ..style = PaintingStyle.fill
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _BoardPainter old) => true;
}
