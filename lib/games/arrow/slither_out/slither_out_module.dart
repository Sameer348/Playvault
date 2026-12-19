import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';
import '../../../core/game_module.dart';
import 'logic/game_engine.dart';
import 'logic/level_generator.dart';
import 'logic/level_model.dart' hide Difficulty;
import 'logic/snake_model.dart';

/// Slither Out, ported from the standalone slither_out app: tap snakes so
/// they slither off the board in the direction they face.
class SlitherOutModule extends GameModule {
  const SlitherOutModule();

  @override
  GameMeta get meta => const GameMeta(
    id: 'slither_out',
    name: 'Slither Out',
    tagline: 'Untangle the snakes, one escape at a time',
    description:
        'Each snake slides head-first in the direction it faces. Tap a '
        'snake with a clear path and it slithers off the board. Blocked '
        'snakes bump and stay put. Find the right order to clear every '
        'snake. Every level is checked to be solvable.',
    category: GameCategory.arrow,
    icon: Icons.gesture_rounded,
    accent: Color(0xFF7E63C9),
    scoreLabel: 'Best level',
    instructions: [
      'Tap a snake to send it out the way its head is pointing.',
      'Walls and other snakes block the way.',
      'Clean solves earn three stars. Undo and hints are free.',
      'Easy starts at level 1, Medium at 41, Hard at 81.',
    ],
  );

  @override
  GameSession createSession(GameLaunch launch) => SlitherOutSession(launch);
}

int _startLevel(Difficulty d) => switch (d) {
  Difficulty.easy => 1,
  Difficulty.medium => 41,
  Difficulty.hard => 81,
};

sealed class SlitherAnim {
  const SlitherAnim(this.snake);
  final SnakeModel snake;
}

class EscapeAnim extends SlitherAnim {
  const EscapeAnim(super.snake);
}

class BumpAnim extends SlitherAnim {
  const BumpAnim(super.snake, this.freeCells);
  final int freeCells;
}

class SlitherOutSession extends GameSession {
  SlitherOutSession(super.launch) {
    final saved = launch.savedState;
    final next = saved?['next'];
    if (next is Map) {
      for (final e in next.entries) {
        if (e.key is String && e.value is int) {
          _next[e.key as String] = e.value as int;
        }
      }
    }
    _number = _next[launch.difficulty.name] ?? _startLevel(launch.difficulty);
    engine = GameEngine(LevelGenerator.build(_number));
    final cur = saved?['current'];
    if (cur is Map &&
        cur['difficulty'] == launch.difficulty.name &&
        cur['level'] == _number) {
      for (final id in (cur['escaped'] as List? ?? const [])) {
        if (id is int) engine.tapSnake(id);
      }
      engine.state.mistakes = (cur['mistakes'] as int?) ?? 0;
    }
    _hud = ValueNotifier(_hudState());
    _actions = [
      GameAction(
        id: 'undo',
        label: 'Undo',
        icon: Icons.undo_rounded,
        onPressed: _undo,
        enabled: engine.canUndo,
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
  late int _number;
  late GameEngine engine;
  late final ValueNotifier<HudState> _hud;
  late final List<GameAction> _actions;
  final ValueNotifier<int> revision = ValueNotifier(0);
  final ValueNotifier<int?> hintSnake = ValueNotifier(null);
  final ValueNotifier<SlitherAnim?> anim = ValueNotifier(null);
  bool _won = false;

  @override
  ValueListenable<HudState> get hud => _hud;
  @override
  List<GameAction> get actions => _actions;

  HudState _hudState() => HudState(
    title: 'Level $_number',
    detail:
        '${engine.state.activeSnakes.length} snakes left'
        '${engine.state.mistakes > 0 ? '  ·  ${engine.state.mistakes} bumps' : ''}',
  );

  void _refresh() {
    _hud.value = _hudState();
    _actions[0].enabled.value = engine.canUndo;
    revision.value++;
  }

  void _haptic(Future<void> Function() f) {
    launch.feel(f);
  }

  void tapCell(GridPos cell) {
    if (isPaused || anim.value != null || _won) return;
    final s = engine.snakeAt(cell);
    if (s == null) return;
    final r = engine.tapSnake(s.id);
    hintSnake.value = null;
    switch (r) {
      case SnakeEscaped():
        _haptic(HapticFeedback.lightImpact);
        anim.value = EscapeAnim(s);
      case SnakeBlocked(:final check):
        _haptic(HapticFeedback.heavyImpact);
        anim.value = BumpAnim(s, check.freeCells);
      case null:
        return;
    }
    _refresh();
  }

  /// The view finished the current animation.
  void animationDone() {
    anim.value = null;
    _refresh();
    if (engine.isComplete) {
      _won = true;
      final cleared = _number;
      _next[launch.difficulty.name] = cleared + 1;
      emit(ScoreUpdated(cleared));
      emit(SaveRequested(_save(includeCurrent: false)));
      final stars = engine.state.stars;
      emit(
        GameCompleted(
          won: true,
          score: cleared,
          title: 'Level $cleared cleared',
          message:
              '${'★' * stars}${'☆' * (3 - stars)}  ·  ${engine.state.moves} moves',
          canContinue: true,
        ),
      );
    } else {
      emit(SaveRequested(_save()));
    }
  }

  void _undo() {
    if (isPaused || anim.value != null || engine.undo() == null) return;
    hintSnake.value = null;
    _haptic(HapticFeedback.selectionClick);
    _refresh();
    emit(SaveRequested(_save()));
  }

  void _hint() {
    if (isPaused || anim.value != null) return;
    hintSnake.value = engine.hint()?.id;
  }

  void _load(int n) {
    _number = n;
    _won = false;
    engine = GameEngine(LevelGenerator.build(n));
    anim.value = null;
    hintSnake.value = null;
    _refresh();
    emit(SaveRequested(_save()));
  }

  @override
  void restart() => _load(_number);

  @override
  void nextRound() => _load(_next[launch.difficulty.name] ?? _number + 1);

  Map<String, dynamic> _save({bool includeCurrent = true}) => {
    'next': {..._next, if (!_won) launch.difficulty.name: _number},
    if (includeCurrent && !_won && engine.state.escapeOrder.isNotEmpty)
      'current': {
        'difficulty': launch.difficulty.name,
        'level': _number,
        'escaped': engine.state.escapeOrder,
        'mistakes': engine.state.mistakes,
      },
  };

  @override
  Map<String, dynamic>? saveState() => _save();

  @override
  Widget buildView(BuildContext context) => _SlitherBoard(session: this);

  @override
  void dispose() {
    _hud.dispose();
    revision.dispose();
    hintSnake.dispose();
    anim.dispose();
    super.dispose();
  }
}

// ---------------------------------------------------------------- view

const _snakeColors = <Color>[
  Color(0xFF43B581),
  Color(0xFFE6B85C),
  Color(0xFFE05A4F),
  Color(0xFF4A90D9),
  Color(0xFF9B6ADE),
  Color(0xFFF2994A),
  Color(0xFFEB6FA8),
  Color(0xFF56CCF2),
  Color(0xFFB6E36B),
  Color(0xFFF2EBDD),
];

class _SlitherBoard extends StatefulWidget {
  const _SlitherBoard({required this.session});
  final SlitherOutSession session;
  @override
  State<_SlitherBoard> createState() => _SlitherBoardState();
}

class _SlitherBoardState extends State<_SlitherBoard>
    with TickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  SlitherOutSession get s => widget.session;

  @override
  void initState() {
    super.initState();
    s.anim.addListener(_onAnim);
  }

  Future<void> _onAnim() async {
    final a = s.anim.value;
    if (a == null) return;
    final level = s.engine.level;
    _c.duration = switch (a) {
      EscapeAnim() => Duration(
        milliseconds:
            260 +
            (a.snake.length + math.max(level.width, level.height)).toInt() * 28,
      ),
      BumpAnim() => const Duration(milliseconds: 380),
    };
    await _c.forward(from: 0);
    if (mounted && s.anim.value == a) s.animationDone();
  }

  @override
  void dispose() {
    s.anim.removeListener(_onAnim);
    _c.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final level = s.engine.level;
        const pad = 16.0;
        final cell = math
            .min(
              (c.maxWidth - pad * 2) / level.width,
              (c.maxHeight - pad * 2) / level.height,
            )
            .clamp(8.0, 64.0);
        return Center(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => s.tapCell(
              GridPos(
                (d.localPosition.dx / cell).floor(),
                (d.localPosition.dy / cell).floor(),
              ),
            ),
            child: AnimatedBuilder(
              animation: Listenable.merge([
                _c,
                _pulse,
                s.revision,
                s.hintSnake,
              ]),
              builder: (context, _) => CustomPaint(
                size: Size(cell * level.width, cell * level.height),
                painter: _SlitherPainter(
                  level: level,
                  engine: s.engine,
                  cell: cell,
                  anim: s.anim.value,
                  t: _c.value,
                  hint: s.hintSnake.value,
                  pulse: _pulse.value,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SlitherPainter extends CustomPainter {
  _SlitherPainter({
    required this.level,
    required this.engine,
    required this.cell,
    required this.anim,
    required this.t,
    required this.hint,
    required this.pulse,
  });

  final LevelModel level;
  final GameEngine engine;
  final double cell;
  final SlitherAnim? anim;
  final double t;
  final int? hint;
  final double pulse;

  Offset _c(GridPos p) => Offset((p.x + 0.5) * cell, (p.y + 0.5) * cell);

  @override
  void paint(Canvas canvas, Size size) {
    final board = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(cell * 0.3),
    );
    canvas.drawRRect(
      board.inflate(cell * 0.15),
      Paint()..color = AppColors.surface,
    );
    final dot = Paint()..color = AppColors.card;
    for (var y = 0; y < level.height; y++) {
      for (var x = 0; x < level.width; x++) {
        canvas.drawCircle(_c(GridPos(x, y)), cell * 0.07, dot);
      }
    }
    for (final w in level.walls) {
      final r = Rect.fromLTWH(
        w.x * cell,
        w.y * cell,
        cell,
        cell,
      ).deflate(cell * 0.06);
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, Radius.circular(cell * 0.2)),
        Paint()..color = const Color(0xFF3A4A41),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          r.deflate(cell * 0.12),
          Radius.circular(cell * 0.14),
        ),
        Paint()..color = const Color(0xFF4B5D52),
      );
    }

    final a = anim;
    for (final sn in engine.state.activeSnakes.values) {
      if (a is BumpAnim && a.snake.id == sn.id) continue;
      _drawSnake(canvas, _points(sn, 0), sn, hinted: sn.id == hint);
    }
    if (a != null) {
      final shift = switch (a) {
        EscapeAnim() =>
          Curves.easeIn.transform(t) *
              (a.snake.length + math.max(level.width, level.height) + 1),
        BumpAnim(:final freeCells) =>
          (freeCells + 0.3) *
              (t < 0.45
                  ? Curves.easeOut.transform(t / 0.45)
                  : 1 - Curves.easeInOut.transform((t - 0.45) / 0.55)),
      };
      canvas.save();
      canvas.clipRect((Offset.zero & size).inflate(cell * 0.15));
      _drawSnake(
        canvas,
        _points(a.snake, shift),
        a.snake,
        error: a is BumpAnim,
      );
      canvas.restore();
    }
  }

  /// Body points (head first) after sliding [shift] cells along the track:
  /// the head moves straight ahead, each body cell follows the one before.
  List<Offset> _points(SnakeModel s, double shift) {
    // Track from tail to head, then straight on past the head.
    final track = [for (final c in s.cells.reversed) _c(c)];
    final dir =
        Offset(s.direction.dx.toDouble(), s.direction.dy.toDouble()) * cell;
    final extra = shift.ceil() + 1;
    for (var i = 1; i <= extra; i++) {
      track.add(_c(s.head) + dir * i.toDouble());
    }
    Offset at(double pos) {
      final i = pos.floor().clamp(0, track.length - 2);
      return Offset.lerp(track[i], track[i + 1], pos - i)!;
    }

    final n = s.length;
    return [for (var k = 0; k < n; k++) at((n - 1 - k) + shift)];
  }

  void _drawSnake(
    Canvas canvas,
    List<Offset> pts,
    SnakeModel s, {
    bool hinted = false,
    bool error = false,
  }) {
    final color = error
        ? AppColors.error
        : _snakeColors[s.colorIndex % _snakeColors.length];
    final path = Path()..moveTo(pts.last.dx, pts.last.dy);
    for (final p in pts.reversed.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    if (hinted) {
      canvas.drawPath(
        path,
        Paint()
          ..color = AppColors.emerald.withValues(alpha: 0.25 + 0.35 * pulse)
          ..style = PaintingStyle.stroke
          ..strokeWidth = cell * 0.9
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = Color.lerp(color, Colors.black, 0.25)!
        ..style = PaintingStyle.stroke
        ..strokeWidth = cell * 0.62
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = cell * 0.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    // Head with eyes looking the way it will move.
    final head = pts.first;
    final d = Offset(s.direction.dx.toDouble(), s.direction.dy.toDouble());
    final perp = Offset(-d.dy, d.dx);
    canvas.drawCircle(head, cell * 0.36, Paint()..color = color);
    for (final side in [-1.0, 1.0]) {
      final eye = head + d * (cell * 0.12) + perp * (cell * 0.15 * side);
      canvas.drawCircle(eye, cell * 0.09, Paint()..color = AppColors.light);
      canvas.drawCircle(
        eye + d * (cell * 0.03),
        cell * 0.045,
        Paint()..color = AppColors.background,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SlitherPainter old) => true;
}
