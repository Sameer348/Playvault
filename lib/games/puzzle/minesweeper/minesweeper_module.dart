import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';
import '../../../core/game_module.dart';
import 'logic/minesweeper_engine.dart';

class MinesweeperModule extends GameModule {
  const MinesweeperModule();

  /// rows × cols and mines per difficulty (portrait shape; landscape
  /// screens show the same board turned sideways).
  static (int, int, int) sizeFor(Difficulty d) => switch (d) {
    Difficulty.easy => (9, 9, 10),
    Difficulty.medium => (14, 10, 24),
    Difficulty.hard => (18, 12, 45),
  };

  @override
  GameMeta get meta => const GameMeta(
    id: 'minesweeper',
    name: 'Minesweeper',
    tagline: 'Clear the field without touching a mine',
    description:
        'Open every square that has no mine. Each number tells how many '
        'mines touch that square. Flag the mines you are sure of. Your first '
        'tap is always safe.',
    category: GameCategory.puzzle,
    icon: Icons.flag_rounded,
    accent: Color(0xFF5D7F6A),
    showTimer: true,
    scoreLabel: 'Best time (s)',
    higherScoreIsBetter: false,
    instructions: [
      'Tap a square to open it. The first tap is always safe.',
      'Long-press, or switch on Flag mode, to place a flag.',
      'Tap an opened number whose mines are all flagged to open the rest '
          'around it.',
      'Open every safe square to win. Opening a mine ends the game.',
    ],
  );

  @override
  GameSession createSession(GameLaunch launch) => MinesweeperSession(launch);
}

class MinesweeperSession extends GameSession {
  MinesweeperSession(super.launch, {this.seed}) {
    final cur = launch.savedState?['current'];
    if (cur is Map && cur['difficulty'] == launch.difficulty.name) {
      engine = MinesweeperEngine.fromJson(
        (cur['state'] as Map).cast<String, Object?>(),
        seed: seed,
      );
      if (engine?.isOver ?? false) engine = null;
      if (engine != null) _elapsedBefore = (cur['seconds'] as int?) ?? 0;
    }
    engine ??= _fresh();
    _hud = ValueNotifier(_hudState());
    _actions = [
      GameAction(
        id: 'flag',
        label: 'Flag mode',
        icon: Icons.flag_outlined,
        onPressed: toggleFlagMode,
      ),
    ];
  }

  final int? seed;
  MinesweeperEngine? engine;
  MinesweeperEngine get e => engine!;
  late final ValueNotifier<HudState> _hud;
  late final List<GameAction> _actions;
  final ValueNotifier<int> revision = ValueNotifier(0);
  bool flagMode = false;

  // Play time: earlier sessions plus the running stopwatch.
  int _elapsedBefore = 0;
  final Stopwatch _clock = Stopwatch();
  int get seconds => _elapsedBefore + _clock.elapsed.inSeconds;

  @override
  int? get elapsedSeconds => seconds;

  MinesweeperEngine _fresh() {
    final (r, c, m) = MinesweeperModule.sizeFor(launch.difficulty);
    return MinesweeperEngine(rows: r, cols: c, mines: m, seed: seed);
  }

  HudState _hudState() => HudState(
    title: '${e.minesLeft} mines left',
    detail: flagMode ? 'Flag mode on: taps place flags' : 'Long-press to flag',
  );

  void _refresh() {
    _hud.value = _hudState();
    revision.value++;
  }

  void _haptic(Future<void> Function() f) {
    launch.feel(f);
  }

  void toggleFlagMode() {
    flagMode = !flagMode;
    _actions.first.active.value = flagMode;
    _haptic(HapticFeedback.selectionClick);
    _refresh();
  }

  void tap(int r, int c) {
    if (isPaused || e.isOver) return;
    if (flagMode && e.state(r, c) != CellState.revealed) {
      flag(r, c);
      return;
    }
    final opened = e.state(r, c) == CellState.revealed
        ? e.chord(r, c)
        : e.reveal(r, c);
    if (opened.isEmpty) return;
    if (!_clock.isRunning && !e.isOver) _clock.start();
    _haptic(HapticFeedback.selectionClick);
    _after();
  }

  void flag(int r, int c) {
    if (isPaused || e.isOver) return;
    if (!e.toggleFlag(r, c)) return;
    _haptic(HapticFeedback.mediumImpact);
    _refresh();
    emit(SaveRequested(_save()));
  }

  void _after() {
    _refresh();
    if (e.status == SweepStatus.won) {
      _clock.stop();
      _haptic(HapticFeedback.heavyImpact);
      final t = math.max(1, seconds);
      emit(ScoreUpdated(t));
      emit(SaveRequested(_save()));
      emit(
        GameCompleted(
          won: true,
          score: t,
          title: 'Field cleared!',
          message: 'Time ${_fmt(t)}',
        ),
      );
    } else if (e.status == SweepStatus.lost) {
      _clock.stop();
      _haptic(HapticFeedback.heavyImpact);
      emit(SaveRequested(_save()));
      emit(
        const GameCompleted(
          won: false,
          score: 0,
          title: 'Boom!',
          message: 'You opened a mine. Try a new field.',
        ),
      );
    } else {
      emit(SaveRequested(_save()));
    }
  }

  static String _fmt(int s) =>
      '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

  @override
  void pause() {
    super.pause();
    _clock.stop();
  }

  @override
  void resume() {
    super.resume();
    if (e.status == SweepStatus.playing) _clock.start();
  }

  @override
  void restart() {
    _clock
      ..stop()
      ..reset();
    _elapsedBefore = 0;
    engine = _fresh();
    _refresh();
    emit(SaveRequested(_save()));
  }

  Map<String, dynamic> _save() => {
    if (!e.isOver && e.status != SweepStatus.ready)
      'current': {
        'difficulty': launch.difficulty.name,
        'state': e.toJson(),
        'seconds': seconds,
      },
  };

  @override
  Map<String, dynamic>? saveState() => _save();

  @override
  ValueListenable<HudState> get hud => _hud;

  @override
  List<GameAction> get actions => _actions;

  @override
  Widget buildView(BuildContext context) => _Field(session: this);

  @override
  void dispose() {
    _hud.dispose();
    revision.dispose();
    super.dispose();
  }
}

const _numberColors = <Color>[
  Colors.transparent,
  Color(0xFF6FA8DC), // 1
  Color(0xFF43B581), // 2
  Color(0xFFD95D52), // 3
  Color(0xFFB48EDB), // 4
  Color(0xFFE6B85C), // 5
  Color(0xFF5FC4C0), // 6
  Color(0xFFF2EBDD), // 7
  Color(0xFFA9B7AD), // 8
];

class _Field extends StatelessWidget {
  const _Field({required this.session});
  final MinesweeperSession session;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final e = session.e;
        // Turn the board sideways when the screen is wider than tall, so
        // cells stay as large as possible. Only the drawing turns.
        final sideways = c.maxWidth > c.maxHeight;
        final vr = sideways ? e.cols : e.rows;
        final vc = sideways ? e.rows : e.cols;
        const pad = 12.0;
        final cell = math.min(
          (c.maxWidth - pad * 2) / vc,
          (c.maxHeight - pad * 2) / vr,
        );
        (int, int) toCell(Offset p) {
          final x = (p.dx / cell).floor().clamp(0, vc - 1);
          final y = (p.dy / cell).floor().clamp(0, vr - 1);
          return sideways ? (x, y) : (y, x);
        }

        return Center(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) {
              final (r, cc) = toCell(d.localPosition);
              session.tap(r, cc);
            },
            onLongPressStart: (d) {
              final (r, cc) = toCell(d.localPosition);
              session.flag(r, cc);
            },
            child: ValueListenableBuilder<int>(
              valueListenable: session.revision,
              builder: (context, _, _) => Semantics(
                label:
                    'Minefield, ${e.minesLeft} mines left'
                    '${e.status == SweepStatus.won ? ', cleared' : ''}',
                child: CustomPaint(
                  size: Size(cell * vc, cell * vr),
                  painter: _FieldPainter(e, cell, sideways),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FieldPainter extends CustomPainter {
  _FieldPainter(this.e, this.cell, this.sideways);
  final MinesweeperEngine e;
  final double cell;
  final bool sideways;

  @override
  void paint(Canvas canvas, Size size) {
    final hidden = Paint()..color = AppColors.cardHigh;
    final hiddenTop = Paint()..color = const Color(0xFF3A4F43);
    final open = Paint()..color = AppColors.surface;
    final boom = Paint()..color = AppColors.error;
    final g = cell * 0.06;
    final lost = e.status == SweepStatus.lost;
    for (var r = 0; r < e.rows; r++) {
      for (var c = 0; c < e.cols; c++) {
        final x = sideways ? r : c;
        final y = sideways ? c : r;
        final rect = Rect.fromLTWH(x * cell, y * cell, cell, cell).deflate(g);
        final rr = RRect.fromRectAndRadius(rect, Radius.circular(cell * 0.16));
        final st = e.state(r, c);
        final mine = e.isMine(r, c);
        if (st == CellState.revealed) {
          canvas.drawRRect(rr, e.exploded == e.index(r, c) ? boom : open);
          if (mine) {
            _mine(canvas, rect.center);
          } else {
            final n = e.adjacent(r, c);
            if (n > 0) _text(canvas, rect.center, '$n', _numberColors[n]);
          }
          continue;
        }
        canvas.drawRRect(rr, hidden);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            rect.deflate(cell * 0.08).translate(0, -cell * 0.03),
            Radius.circular(cell * 0.12),
          ),
          hiddenTop,
        );
        if (st == CellState.flagged) {
          final wrong = lost && !mine;
          _flag(canvas, rect.center, wrong);
        } else if (lost && mine) {
          _mine(canvas, rect.center);
        }
      }
    }
  }

  void _text(Canvas canvas, Offset c, String s, Color color) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          color: color,
          fontSize: cell * 0.58,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
  }

  void _mine(Canvas canvas, Offset c) {
    final p = Paint()..color = const Color(0xFF111A18);
    canvas.drawCircle(c, cell * 0.22, p);
    final spike = Paint()
      ..color = const Color(0xFF111A18)
      ..strokeWidth = cell * 0.07
      ..strokeCap = StrokeCap.round;
    for (var k = 0; k < 4; k++) {
      final a = k * math.pi / 4;
      final d = Offset(math.cos(a), math.sin(a)) * cell * 0.32;
      canvas.drawLine(c - d, c + d, spike);
    }
    canvas.drawCircle(
      c - Offset(cell * 0.07, cell * 0.07),
      cell * 0.05,
      Paint()..color = Colors.white70,
    );
  }

  void _flag(Canvas canvas, Offset c, bool wrong) {
    final pole = Paint()
      ..color = AppColors.light
      ..strokeWidth = cell * 0.06
      ..strokeCap = StrokeCap.round;
    final top = c + Offset(-cell * 0.08, -cell * 0.26);
    canvas.drawLine(top, c + Offset(-cell * 0.08, cell * 0.24), pole);
    final flag = Path()
      ..moveTo(top.dx, top.dy)
      ..lineTo(top.dx + cell * 0.3, top.dy + cell * 0.1)
      ..lineTo(top.dx, top.dy + cell * 0.22)
      ..close();
    canvas.drawPath(
      flag,
      Paint()..color = wrong ? AppColors.textMuted : AppColors.gold,
    );
    if (wrong) {
      final x = Paint()
        ..color = AppColors.error
        ..strokeWidth = cell * 0.07
        ..strokeCap = StrokeCap.round;
      final d = cell * 0.26;
      canvas.drawLine(c + Offset(-d, -d), c + Offset(d, d), x);
      canvas.drawLine(c + Offset(d, -d), c + Offset(-d, d), x);
    }
  }

  @override
  bool shouldRepaint(covariant _FieldPainter old) => true;
}
