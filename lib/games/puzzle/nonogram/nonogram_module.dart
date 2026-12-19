import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';
import '../../../core/game_module.dart';
import 'logic/nonogram_engine.dart';

class NonogramModule extends GameModule {
  const NonogramModule();

  static int sizeFor(Difficulty d) => switch (d) {
    Difficulty.easy => 5,
    Difficulty.medium => 8,
    Difficulty.hard => 10,
  };

  @override
  GameMeta get meta => const GameMeta(
    id: 'nonogram',
    name: 'Picture Logic',
    tagline: 'Number clues paint a hidden picture',
    description:
        'The numbers beside each row and above each column give the runs of '
        'filled squares in that line, in order. Use them to work out which '
        'squares to fill. Every puzzle can be solved by logic alone.',
    category: GameCategory.puzzle,
    icon: Icons.grid_on_rounded,
    accent: Color(0xFF4F8A6E),
    showTimer: true,
    scoreLabel: 'Best time',
    higherScoreIsBetter: false,
    instructions: [
      '"3 1" means a run of three filled squares, a gap, then one.',
      'Tap or drag to fill squares.',
      'Switch to Mark to put an ✕ on squares you know are empty.',
      'A clue fades when its line is complete.',
      'Each hint costs 20 seconds.',
    ],
  );

  @override
  GameSession createSession(GameLaunch launch) => NonogramSession(launch);
}

class NonogramSession extends GameSession {
  NonogramSession(super.launch, {this.seed}) {
    final cur = launch.savedState?['current'];
    if (cur is Map && cur['difficulty'] == launch.difficulty.name) {
      puzzle = Nonogram.fromJson((cur['state'] as Map).cast());
      if (puzzle?.isSolved ?? false) puzzle = null;
      if (puzzle != null) _before = (cur['seconds'] as int?) ?? 0;
    }
    puzzle ??= _fresh();
    _hud = ValueNotifier(_hudState());
    _actions = [
      GameAction(
        id: 'mark',
        label: 'Mark',
        icon: Icons.close_rounded,
        onPressed: toggleMark,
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
  Nonogram? puzzle;
  Nonogram get g => puzzle!;
  late final ValueNotifier<HudState> _hud;
  late final List<GameAction> _actions;
  final ValueNotifier<int> revision = ValueNotifier(0);
  bool marking = false;
  bool _done = false;
  int _before = 0;
  final Stopwatch _clock = Stopwatch();
  int get seconds => _before + _clock.elapsed.inSeconds;

  @override
  int? get elapsedSeconds => seconds;

  Nonogram _fresh() {
    final n = NonogramModule.sizeFor(launch.difficulty);
    return Nonogram.generate(n, n, seed: seed);
  }

  HudState _hudState() {
    final filled = g.board.where((c) => c == Cell.filled).length;
    final total = g.solution.where((x) => x).length;
    return HudState(
      title: '${g.rows} × ${g.cols}',
      detail: '$filled / $total filled',
    );
  }

  void _haptic(Future<void> Function() f) {
    launch.feel(f);
  }

  void toggleMark() {
    marking = !marking;
    _actions.first.active.value = marking;
    _haptic(HapticFeedback.selectionClick);
  }

  /// What a stroke starting on cell [i] will paint.
  Cell targetFor(int i) {
    final cur = g.board[i];
    if (marking) return cur == Cell.marked ? Cell.empty : Cell.marked;
    return cur == Cell.filled ? Cell.empty : Cell.filled;
  }

  /// Paints [i] with [v]; returns true if it changed.
  bool paint(int i, Cell v) {
    if (isPaused || _done || g.board[i] == v) return false;
    // A stroke that fills never overwrites marks, and vice versa, so a drag
    // across known cells does not undo them.
    if (v != Cell.empty && g.board[i] != Cell.empty) return false;
    g.set(i, v);
    _haptic(HapticFeedback.selectionClick);
    _changed();
    return true;
  }

  void hint() {
    if (isPaused || _done) return;
    if (g.hint(math.Random(seed)) == null) return;
    _before += 20;
    _haptic(HapticFeedback.lightImpact);
    emit(const GameNotice('Hint: +20 seconds'));
    _changed();
  }

  void _changed() {
    _hud.value = _hudState();
    revision.value++;
    if (g.isSolved) {
      _done = true;
      _clock.stop();
      // Clear stray marks so the finished picture is clean.
      for (var i = 0; i < g.board.length; i++) {
        if (g.board[i] == Cell.marked) g.set(i, Cell.empty);
      }
      revision.value++;
      _haptic(HapticFeedback.heavyImpact);
      emit(ScoreUpdated(seconds));
      emit(SaveRequested(_save()));
      final m = seconds ~/ 60, s = seconds % 60;
      emit(
        GameCompleted(
          won: true,
          score: seconds,
          title: 'Picture complete!',
          message: '$m:${s.toString().padLeft(2, '0')}',
        ),
      );
    } else {
      emit(SaveRequested(_save()));
    }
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
    puzzle = _fresh();
    _done = false;
    _before = 0;
    _clock
      ..reset()
      ..start();
    _hud.value = _hudState();
    revision.value++;
    emit(SaveRequested(_save()));
  }

  Map<String, dynamic> _save() => {
    if (!_done && g.board.any((c) => c != Cell.empty))
      'current': {
        'difficulty': launch.difficulty.name,
        'state': g.toJson(),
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
  Widget buildView(BuildContext context) => _Board(session: this);

  @override
  void dispose() {
    _clock.stop();
    _hud.dispose();
    revision.dispose();
    super.dispose();
  }
}

class _Board extends StatefulWidget {
  const _Board({required this.session});
  final NonogramSession session;

  @override
  State<_Board> createState() => _BoardState();
}

class _BoardState extends State<_Board> {
  Cell? _stroke;
  int? _last;

  int? _cellAt(Offset local, double cell, double left, double top) {
    final g = widget.session.g;
    final c = ((local.dx - left) / cell).floor();
    final r = ((local.dy - top) / cell).floor();
    if (r < 0 || c < 0 || r >= g.rows || c >= g.cols) return null;
    return r * g.cols + c;
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    return LayoutBuilder(
      builder: (context, box) {
        return ValueListenableBuilder<int>(
          valueListenable: s.revision,
          builder: (context, _, _) {
            final g = s.g;
            final rowClues = [for (var r = 0; r < g.rows; r++) g.rowClue(r)];
            final colClues = [for (var c = 0; c < g.cols; c++) g.colClue(c)];
            final maxRow = rowClues.map((x) => x.length).reduce(math.max);
            final maxCol = colClues.map((x) => x.length).reduce(math.max);
            // Clue numbers take about 0.55 of a cell each.
            const k = 0.6;
            final cell = math.min(
              (box.maxWidth - 24) / (g.cols + maxRow * k + 0.3),
              (box.maxHeight - 24) / (g.rows + maxCol * k + 0.3),
            );
            final left = (maxRow * k + 0.3) * cell;
            final top = (maxCol * k + 0.3) * cell;
            final w = left + g.cols * cell, h = top + g.rows * cell;
            final font = math.min(cell * 0.46, 18.0);

            void start(Offset p) {
              final i = _cellAt(p, cell, left, top);
              if (i == null) return;
              _stroke = s.targetFor(i);
              _last = i;
              s.paint(i, _stroke!);
            }

            void move(Offset p) {
              final i = _cellAt(p, cell, left, top);
              if (i == null || i == _last || _stroke == null) return;
              _last = i;
              s.paint(i, _stroke!);
            }

            return Center(
              child: SizedBox(
                width: w,
                height: h,
                child: Stack(
                  children: [
                    // Column clues.
                    for (var c = 0; c < g.cols; c++)
                      Positioned(
                        left: left + c * cell,
                        top: 0,
                        width: cell,
                        height: top - 2,
                        child: _Clue(
                          numbers: colClues[c],
                          vertical: true,
                          done: g.colDone(c),
                          font: font,
                          label: 'Column ${c + 1}',
                        ),
                      ),
                    // Row clues.
                    for (var r = 0; r < g.rows; r++)
                      Positioned(
                        left: 0,
                        top: top + r * cell,
                        width: left - 4,
                        height: cell,
                        child: _Clue(
                          numbers: rowClues[r],
                          vertical: false,
                          done: g.rowDone(r),
                          font: font,
                          label: 'Row ${r + 1}',
                        ),
                      ),
                    Positioned(
                      left: left,
                      top: top,
                      width: g.cols * cell,
                      height: g.rows * cell,
                      child: CustomPaint(painter: _GridPainter(g, cell)),
                    ),
                    // Touch layer over the grid.
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        dragStartBehavior: DragStartBehavior.down,
                        onTapDown: (d) => start(d.localPosition),
                        onTapUp: (_) => _stroke = null,
                        onPanStart: (d) {
                          // onTapDown already painted the first cell.
                          if (_stroke == null) start(d.localPosition);
                        },
                        onPanUpdate: (d) => move(d.localPosition),
                        onPanEnd: (_) => _stroke = null,
                      ),
                    ),
                    // Screen-reader cells (the painter draws the visuals).
                    for (var i = 0; i < g.board.length; i++)
                      Positioned(
                        left: left + (i % g.cols) * cell,
                        top: top + (i ~/ g.cols) * cell,
                        width: cell,
                        height: cell,
                        child: Semantics(
                          button: true,
                          label:
                              'Row ${i ~/ g.cols + 1}, column ${i % g.cols + 1}, '
                              '${switch (g.board[i]) {
                                Cell.empty => 'empty',
                                Cell.filled => 'filled',
                                Cell.marked => 'marked empty',
                              }}',
                          onTap: () => s.paint(i, s.targetFor(i)),
                          child: const SizedBox.expand(),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _Clue extends StatelessWidget {
  const _Clue({
    required this.numbers,
    required this.vertical,
    required this.done,
    required this.font,
    required this.label,
  });
  final List<int> numbers;
  final bool vertical;
  final bool done;
  final double font;
  final String label;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: font,
      fontWeight: FontWeight.w700,
      height: 1.15,
      color: done ? AppColors.textMuted.withValues(alpha: 0.4) : AppColors.text,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final items = [for (final n in numbers) Text('$n', style: style)];
    return Semantics(
      label: '$label clue ${numbers.join(' ')}${done ? ', complete' : ''}',
      child: ExcludeSemantics(
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.surface.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(4),
          ),
          padding: const EdgeInsets.all(2),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: vertical
                ? Alignment.bottomCenter
                : Alignment.centerRight,
            child: vertical
                ? Column(mainAxisSize: MainAxisSize.min, children: items)
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final t in items)
                        Padding(
                          padding: EdgeInsets.only(left: font * 0.3),
                          child: t,
                        ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  _GridPainter(this.g, this.cell);
  final Nonogram g;
  final double cell;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = AppColors.light);
    final fill = Paint()..color = const Color(0xFF22302A);
    final mark = Paint()
      ..color = AppColors.error.withValues(alpha: 0.75)
      ..strokeWidth = math.max(cell * 0.07, 1.5)
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < g.board.length; i++) {
      final rect = Rect.fromLTWH(
        (i % g.cols) * cell,
        (i ~/ g.cols) * cell,
        cell,
        cell,
      );
      switch (g.board[i]) {
        case Cell.filled:
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              rect.deflate(1.5),
              const Radius.circular(3),
            ),
            fill,
          );
        case Cell.marked:
          final d = rect.deflate(cell * 0.3);
          canvas
            ..drawLine(d.topLeft, d.bottomRight, mark)
            ..drawLine(d.topRight, d.bottomLeft, mark);
        case Cell.empty:
          break;
      }
    }
    final thin = Paint()
      ..color = const Color(0x33000000)
      ..strokeWidth = 1;
    final thick = Paint()
      ..color = const Color(0x88000000)
      ..strokeWidth = 2;
    for (var c = 0; c <= g.cols; c++) {
      canvas.drawLine(
        Offset(c * cell, 0),
        Offset(c * cell, size.height),
        c % 5 == 0 || c == g.cols ? thick : thin,
      );
    }
    for (var r = 0; r <= g.rows; r++) {
      canvas.drawLine(
        Offset(0, r * cell),
        Offset(size.width, r * cell),
        r % 5 == 0 || r == g.rows ? thick : thin,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter old) => true;
}
