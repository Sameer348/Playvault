import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';
import '../../../core/game_module.dart';
import 'logic/sudoku_engine.dart';

class SudokuModule extends GameModule {
  const SudokuModule();

  static int cluesFor(Difficulty d) => switch (d) {
    Difficulty.easy => 40,
    Difficulty.medium => 32,
    Difficulty.hard => 26,
  };

  @override
  GameMeta get meta => const GameMeta(
    id: 'sudoku',
    name: 'Sudoku',
    tagline: 'Nine digits, one answer',
    description:
        'Fill the grid so every row, column and 3×3 box holds the digits 1 '
        'to 9 once. Every puzzle is generated on your device and checked to '
        'have exactly one solution.',
    category: GameCategory.puzzle,
    icon: Icons.grid_3x3_rounded,
    accent: Color(0xFF4F7A8C),
    showTimer: true,
    scoreLabel: 'Best time (s)',
    higherScoreIsBetter: false,
    instructions: [
      'Tap a square, then tap a digit below.',
      'Notes mode writes small pencil marks instead.',
      'Wrong digits turn red. Undo or Erase to fix them.',
      'Hint fills in the selected square (or the next one).',
    ],
  );

  @override
  GameSession createSession(GameLaunch launch) => SudokuSession(launch);
}

class SudokuSession extends GameSession {
  SudokuSession(super.launch, {this.seed}) {
    final cur = launch.savedState?['current'];
    if (cur is Map && cur['difficulty'] == launch.difficulty.name) {
      engine = SudokuEngine.fromJson((cur['state'] as Map).cast());
      if (engine?.isSolved ?? false) engine = null;
      if (engine != null) _elapsedBefore = (cur['seconds'] as int?) ?? 0;
    }
    engine ??= _fresh();
    _hud = ValueNotifier(_hudState());
    _actions = [
      GameAction(
        id: 'undo',
        label: 'Undo',
        icon: Icons.undo_rounded,
        onPressed: undo,
        enabled: e.canUndo,
      ),
      GameAction(
        id: 'notes',
        label: 'Notes',
        icon: Icons.edit_note_rounded,
        onPressed: toggleNotes,
      ),
      GameAction(
        id: 'erase',
        label: 'Erase',
        icon: Icons.backspace_outlined,
        onPressed: erase,
      ),
      GameAction(
        id: 'hint',
        label: 'Hint',
        icon: Icons.lightbulb_outline_rounded,
        onPressed: hint,
      ),
    ];
    _clock.start();
  }

  final int? seed;
  SudokuEngine? engine;
  SudokuEngine get e => engine!;
  late final ValueNotifier<HudState> _hud;
  late final List<GameAction> _actions;
  final ValueNotifier<int> revision = ValueNotifier(0);
  int? selected;
  bool notesMode = false;
  bool _done = false;

  int _elapsedBefore = 0;
  final Stopwatch _clock = Stopwatch();
  int get seconds => _elapsedBefore + _clock.elapsed.inSeconds;

  @override
  int? get elapsedSeconds => seconds;

  SudokuEngine _fresh() => SudokuEngine.generate(
    clues: SudokuModule.cluesFor(launch.difficulty),
    seed: seed,
  );

  HudState _hudState() => HudState(
    title: launch.difficulty.label,
    detail:
        '${e.mistakes} ${e.mistakes == 1 ? 'mistake' : 'mistakes'}'
        '${e.hintsUsed > 0 ? '  ·  ${e.hintsUsed} hints' : ''}'
        '${notesMode ? '  ·  notes on' : ''}',
  );

  void _refresh() {
    _hud.value = _hudState();
    _actions[0].enabled.value = e.canUndo && !_done;
    revision.value++;
  }

  void _haptic(Future<void> Function() f) {
    launch.feel(f);
  }

  void select(int i) {
    if (isPaused || _done) return;
    selected = i;
    _haptic(HapticFeedback.selectionClick);
    _refresh();
  }

  void input(int d) {
    final i = selected;
    if (isPaused || _done || i == null) return;
    final changed = notesMode ? e.toggleNote(i, d) : e.place(i, d);
    if (!changed) return;
    if (!notesMode && e.values[i] != e.solution[i]) {
      _haptic(HapticFeedback.heavyImpact);
    } else {
      _haptic(HapticFeedback.lightImpact);
    }
    _after();
  }

  void toggleNotes() {
    notesMode = !notesMode;
    _actions[1].active.value = notesMode;
    _refresh();
  }

  void erase() {
    final i = selected;
    if (isPaused || _done || i == null || !e.erase(i)) return;
    _after();
  }

  void hint() {
    if (isPaused || _done) return;
    final i = e.hint(selected);
    if (i == null) return;
    selected = i;
    _haptic(HapticFeedback.mediumImpact);
    _after();
  }

  void undo() {
    if (isPaused || _done || !e.undo()) return;
    _after();
  }

  void _after() {
    _refresh();
    if (!e.isSolved) {
      emit(SaveRequested(_save()));
      return;
    }
    _done = true;
    _clock.stop();
    selected = null;
    _refresh();
    final t = math.max(1, seconds);
    _haptic(HapticFeedback.heavyImpact);
    emit(ScoreUpdated(t));
    emit(SaveRequested(_save()));
    emit(
      GameCompleted(
        won: true,
        score: t,
        title: 'Solved!',
        message:
            'Time ${t ~/ 60}:${(t % 60).toString().padLeft(2, '0')}  ·  '
            '${e.mistakes} mistakes  ·  ${e.hintsUsed} hints',
      ),
    );
  }

  @override
  void pause() {
    super.pause();
    _clock.stop();
  }

  @override
  void resume() {
    super.resume();
    if (!_done) _clock.start();
  }

  @override
  void restart() {
    engine = _fresh();
    _done = false;
    selected = null;
    _elapsedBefore = 0;
    _clock
      ..reset()
      ..start();
    _refresh();
    emit(SaveRequested(_save()));
  }

  Map<String, dynamic> _save() => {
    if (!_done)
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
  Widget buildView(BuildContext context) => _SudokuView(session: this);

  @override
  void dispose() {
    _clock.stop();
    _hud.dispose();
    revision.dispose();
    super.dispose();
  }
}

class _SudokuView extends StatelessWidget {
  const _SudokuView({required this.session});
  final SudokuSession session;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: session.revision,
      builder: (context, _, _) => LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth > c.maxHeight;
          const gap = 12.0;
          // Board takes what is left after the digit pad.
          final padShort = wide
              ? math.min(c.maxWidth * 0.32, 220.0)
              : math.min(c.maxHeight * 0.16, 72.0);
          final board = wide
              ? math.min(c.maxHeight - gap * 2, c.maxWidth - padShort - gap * 3)
              : math.min(
                  c.maxWidth - gap * 2,
                  c.maxHeight - padShort - gap * 3,
                );
          final grid = _Grid(session: session, side: board);
          final pad = _DigitPad(
            session: session,
            columns: wide ? 3 : 9,
            width: wide ? padShort : board,
          );
          return Center(
            child: Flex(
              direction: wide ? Axis.horizontal : Axis.vertical,
              mainAxisSize: MainAxisSize.min,
              children: [
                grid,
                SizedBox(width: gap * 1.5, height: gap * 1.5),
                pad,
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Grid extends StatelessWidget {
  const _Grid({required this.session, required this.side});
  final SudokuSession session;
  final double side;

  @override
  Widget build(BuildContext context) {
    final cell = side / 9;
    return GestureDetector(
      onTapUp: (d) {
        final r = (d.localPosition.dy / cell).floor().clamp(0, 8);
        final c = (d.localPosition.dx / cell).floor().clamp(0, 8);
        session.select(r * 9 + c);
      },
      child: Semantics(
        label: 'Sudoku grid',
        child: CustomPaint(
          size: Size.square(side),
          painter: _GridPainter(session.e, session.selected),
        ),
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  _GridPainter(this.e, this.selected);
  final SudokuEngine e;
  final int? selected;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / 9;
    final outer = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(Radii.sm),
    );
    canvas.save();
    canvas.clipRRect(outer);
    canvas.drawRect(Offset.zero & size, Paint()..color = AppColors.surface);
    final sel = selected;
    final selDigit = sel == null ? 0 : e.values[sel];
    for (var i = 0; i < 81; i++) {
      final rect = Rect.fromLTWH(colOf(i) * cell, rowOf(i) * cell, cell, cell);
      Color? fill;
      if (sel != null) {
        if (i == sel) {
          fill = AppColors.emerald.withValues(alpha: 0.45);
        } else if (selDigit != 0 && e.values[i] == selDigit) {
          fill = AppColors.emerald.withValues(alpha: 0.22);
        } else if (rowOf(i) == rowOf(sel) ||
            colOf(i) == colOf(sel) ||
            boxOf(i) == boxOf(sel)) {
          fill = AppColors.card;
        }
      }
      if (fill != null) canvas.drawRect(rect, Paint()..color = fill);
      final v = e.values[i];
      if (v != 0) {
        final wrong = v != e.solution[i];
        _text(
          canvas,
          rect.center,
          '$v',
          cell * 0.6,
          e.isGiven(i)
              ? AppColors.text
              : wrong
              ? AppColors.error
              : AppColors.gold,
          e.isGiven(i) ? FontWeight.w700 : FontWeight.w600,
        );
      } else if (e.notes[i] != 0) {
        for (var d = 1; d <= 9; d++) {
          if (e.notes[i] & (1 << d) == 0) continue;
          final o =
              rect.topLeft +
              Offset(
                ((d - 1) % 3 + 0.5) * cell / 3,
                ((d - 1) ~/ 3 + 0.5) * cell / 3,
              );
          _text(
            canvas,
            o,
            '$d',
            cell * 0.24,
            AppColors.textMuted,
            FontWeight.w600,
          );
        }
      }
    }
    final thin = Paint()
      ..color = AppColors.outline
      ..strokeWidth = 1;
    final thick = Paint()
      ..color = AppColors.textMuted.withValues(alpha: 0.7)
      ..strokeWidth = 2;
    for (var k = 1; k < 9; k++) {
      final p = k % 3 == 0 ? thick : thin;
      canvas.drawLine(Offset(k * cell, 0), Offset(k * cell, size.height), p);
      canvas.drawLine(Offset(0, k * cell), Offset(size.width, k * cell), p);
    }
    canvas.restore();
    canvas.drawRRect(
      outer,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = AppColors.textMuted.withValues(alpha: 0.7),
    );
  }

  void _text(
    Canvas canvas,
    Offset c,
    String s,
    double size,
    Color color,
    FontWeight w,
  ) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(color: color, fontSize: size, fontWeight: w),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _GridPainter old) => true;
}

class _DigitPad extends StatelessWidget {
  const _DigitPad({
    required this.session,
    required this.columns,
    required this.width,
  });
  final SudokuSession session;
  final int columns;
  final double width;

  @override
  Widget build(BuildContext context) {
    const spacing = 6.0;
    final w = (width - spacing * (columns - 1)) / columns;
    final h = columns == 9
        ? math.max(w * 1.35, kMinTouch)
        : math.max(w * 0.8, kMinTouch);
    return SizedBox(
      width: width,
      child: Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: [for (var d = 1; d <= 9; d++) _digit(context, d, w, h)],
      ),
    );
  }

  Widget _digit(BuildContext context, int d, double w, double h) {
    final left = 9 - session.e.placed(d);
    final enabled = left > 0;
    return SizedBox(
      width: w,
      height: h,
      child: Material(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(Radii.sm),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.sm),
          onTap: enabled ? () => session.input(d) : null,
          child: Semantics(
            button: true,
            label: 'Digit $d, $left left',
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: FittedBox(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$d',
                      style: TextStyle(
                        fontSize: math.min(w, h) * 0.5,
                        fontWeight: FontWeight.w700,
                        color: enabled
                            ? (session.notesMode
                                  ? AppColors.textMuted
                                  : AppColors.text)
                            : AppColors.textMuted.withValues(alpha: 0.3),
                      ),
                    ),
                    if (enabled)
                      Text(
                        '$left',
                        style: TextStyle(
                          fontSize: math.min(w, h) * 0.2,
                          color: AppColors.textMuted,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
