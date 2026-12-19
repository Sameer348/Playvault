import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';
import '../../../core/game_module.dart';
import 'logic/word_search_engine.dart';

class WordSearchModule extends GameModule {
  const WordSearchModule();

  /// rows, cols, words, directions.
  static (int, int, int, int) setupFor(Difficulty d) => switch (d) {
    Difficulty.easy => (8, 8, 6, 2),
    Difficulty.medium => (10, 10, 8, 4),
    Difficulty.hard => (12, 12, 10, 8),
  };

  @override
  GameMeta get meta => const GameMeta(
    id: 'word_search',
    name: 'Word Search',
    tagline: 'Find the hidden words',
    description:
        'A grid of letters hides a list of themed words. Drag across a word '
        'to circle it. Easy words run right or down; harder grids hide them '
        'diagonally and backwards too.',
    category: GameCategory.word,
    icon: Icons.manage_search_rounded,
    accent: Color(0xFF5E8F6F),
    showTimer: true,
    scoreLabel: 'Best time (s)',
    higherScoreIsBetter: false,
    instructions: [
      'Drag from the first letter of a word to the last.',
      'Or tap the first letter, then the last.',
      'Words can run in a straight line only.',
      'Hint lights up the first letter of a word you have not found.',
    ],
  );

  @override
  GameSession createSession(GameLaunch launch) => WordSearchSession(launch);
}

const _found = [
  Color(0xFF43B581),
  Color(0xFFE6B85C),
  Color(0xFF5B9BD5),
  Color(0xFFD9825B),
  Color(0xFFB48EDB),
  Color(0xFF6FC2B0),
  Color(0xFFEB7FA6),
  Color(0xFFA7C45A),
];

class WordSearchSession extends GameSession {
  WordSearchSession(super.launch, {this.seed}) {
    final cur = launch.savedState?['current'];
    if (cur is Map && cur['difficulty'] == launch.difficulty.name) {
      puzzle = WordSearch.fromJson((cur['state'] as Map).cast());
      if (puzzle?.isComplete ?? false) puzzle = null;
      if (puzzle != null) _before = (cur['seconds'] as int?) ?? 0;
    }
    puzzle ??= _fresh();
    _hud = ValueNotifier(_hudState());
    _actions = [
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
  WordSearch? puzzle;
  WordSearch get g => puzzle!;
  late final ValueNotifier<HudState> _hud;
  late final List<GameAction> _actions;
  final ValueNotifier<int> revision = ValueNotifier(0);

  /// Live selection while dragging (or after the first tap).
  int? anchor;
  int? cursor;

  /// Cell lit by the last hint.
  int? hinted;
  int hints = 0;
  bool _done = false;

  int _before = 0;
  final Stopwatch _clock = Stopwatch();
  int get seconds => _before + _clock.elapsed.inSeconds;

  @override
  int? get elapsedSeconds => seconds;

  WordSearch _fresh() {
    final (r, c, n, d) = WordSearchModule.setupFor(launch.difficulty);
    return WordSearch.generate(
      rows: r,
      cols: c,
      count: n,
      directions: d,
      seed: seed,
    );
  }

  HudState _hudState() => HudState(
    title: g.theme,
    detail: '${g.found.length} / ${g.words.length} words',
  );

  void _refresh() {
    _hud.value = _hudState();
    revision.value++;
  }

  void _haptic(Future<void> Function() f) {
    launch.feel(f);
  }

  /// The straight line from [anchor] towards [cursor], snapped to the
  /// nearest of the eight directions.
  List<int> get preview {
    final a = anchor, b = cursor;
    if (a == null) return const [];
    if (b == null || b == a) return [a];
    final r0 = a ~/ g.cols, c0 = a % g.cols;
    final dr = b ~/ g.cols - r0, dc = b % g.cols - c0;
    final angle = math.atan2(dr.toDouble(), dc.toDouble());
    final octant = (angle / (math.pi / 4)).round();
    final sr = [0, 1, 1, 1, 0, -1, -1, -1][(octant + 8) % 8];
    final sc = [1, 1, 0, -1, -1, -1, 0, 1][(octant + 8) % 8];
    var n = math.max(dr.abs(), dc.abs());
    // Stay inside the grid.
    while (n > 0) {
      final er = r0 + sr * n, ec = c0 + sc * n;
      if (er >= 0 && er < g.rows && ec >= 0 && ec < g.cols) break;
      n--;
    }
    return [for (var k = 0; k <= n; k++) (r0 + sr * k) * g.cols + c0 + sc * k];
  }

  void dragStart(int cell) {
    if (isPaused || _done) return;
    anchor = cell;
    cursor = cell;
    revision.value++;
  }

  void dragUpdate(int cell) {
    if (anchor == null || cursor == cell) return;
    cursor = cell;
    revision.value++;
  }

  void dragEnd() {
    final line = preview;
    if (line.length < 2) return; // a tap: keep the anchor for tap-tap
    _try(line);
  }

  /// Tap-tap selection: first tap anchors, second tap completes.
  void tapCell(int cell) {
    if (isPaused || _done) return;
    if (anchor == null || anchor == cell) {
      anchor = anchor == cell ? null : cell;
      cursor = anchor;
      revision.value++;
      return;
    }
    cursor = cell;
    _try(preview);
  }

  void _try(List<int> line) {
    final hit = g.select(line.first, line.last);
    anchor = null;
    cursor = null;
    if (hit != null) {
      if (hinted != null && g.cellsOf(g.words[hit]).contains(hinted)) {
        hinted = null;
      }
      _haptic(HapticFeedback.mediumImpact);
      if (g.isComplete) {
        _finish();
        return;
      }
      emit(SaveRequested(_save()));
    } else if (line.length > 1) {
      _haptic(HapticFeedback.lightImpact);
    }
    _refresh();
  }

  void hint() {
    if (_done || isPaused) return;
    final missing = [
      for (var i = 0; i < g.words.length; i++)
        if (!g.found.contains(i)) i,
    ];
    if (missing.isEmpty) return;
    hinted = g.words[missing.first].start;
    hints++;
    // Each hint costs 15 seconds.
    _before += 15;
    _haptic(HapticFeedback.selectionClick);
    emit(const GameNotice('Hint: +15 seconds'));
    _refresh();
  }

  void _finish() {
    _done = true;
    _clock.stop();
    _haptic(HapticFeedback.heavyImpact);
    _refresh();
    emit(ScoreUpdated(seconds));
    emit(SaveRequested(_save()));
    final m = seconds ~/ 60, s = seconds % 60;
    emit(
      GameCompleted(
        won: true,
        score: seconds,
        title: 'All words found!',
        message:
            '${g.theme}  ·  $m:${s.toString().padLeft(2, '0')}'
            '${hints > 0 ? '  ·  $hints hint${hints == 1 ? '' : 's'}' : ''}',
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
    puzzle = _fresh();
    anchor = null;
    cursor = null;
    hinted = null;
    hints = 0;
    _done = false;
    _before = 0;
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
  Widget buildView(BuildContext context) => _View(session: this);

  @override
  void dispose() {
    _clock.stop();
    _hud.dispose();
    revision.dispose();
    super.dispose();
  }
}

class _View extends StatelessWidget {
  const _View({required this.session});
  final WordSearchSession session;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth > c.maxHeight * 1.15;
        return ValueListenableBuilder<int>(
          valueListenable: session.revision,
          builder: (context, _, _) {
            final list = _WordList(session: session, wide: wide);
            return Padding(
              padding: const EdgeInsets.all(Space.md),
              child: wide
                  ? Row(
                      children: [
                        Expanded(flex: 3, child: _Grid(session: session)),
                        const SizedBox(width: Space.lg),
                        Expanded(flex: 2, child: list),
                      ],
                    )
                  : Column(
                      children: [
                        Expanded(child: _Grid(session: session)),
                        const SizedBox(height: Space.md),
                        list,
                      ],
                    ),
            );
          },
        );
      },
    );
  }
}

class _WordList extends StatelessWidget {
  const _WordList({required this.session, required this.wide});
  final WordSearchSession session;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final g = session.g;
    final words = [...g.words]..sort((a, b) => a.word.compareTo(b.word));
    final chips = Wrap(
      spacing: Space.sm,
      runSpacing: Space.sm,
      alignment: wide ? WrapAlignment.start : WrapAlignment.center,
      children: [
        for (final w in words)
          () {
            final idx = g.words.indexOf(w);
            final order = g.found.indexOf(idx);
            final done = order >= 0;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: done
                    ? _found[order % _found.length].withValues(alpha: 0.22)
                    : AppColors.card,
                borderRadius: BorderRadius.circular(Radii.sm),
              ),
              child: Text(
                w.word,
                semanticsLabel: '${w.word}${done ? ', found' : ''}',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.8,
                  color: done ? AppColors.textMuted : AppColors.text,
                  decoration: done ? TextDecoration.lineThrough : null,
                  decorationColor: AppColors.textMuted,
                ),
              ),
            );
          }(),
      ],
    );
    return wide ? Center(child: SingleChildScrollView(child: chips)) : chips;
  }
}

class _Grid extends StatelessWidget {
  const _Grid({required this.session});
  final WordSearchSession session;

  @override
  Widget build(BuildContext context) {
    final g = session.g;
    return LayoutBuilder(
      builder: (context, c) {
        final cell = math.min(c.maxWidth / g.cols, c.maxHeight / g.rows);
        final w = cell * g.cols, h = cell * g.rows;
        int? cellAt(Offset p) {
          final col = (p.dx / cell).floor(), row = (p.dy / cell).floor();
          if (col < 0 || col >= g.cols || row < 0 || row >= g.rows) {
            return null;
          }
          return row * g.cols + col;
        }

        final preview = session.preview;
        return Center(
          child: Container(
            width: w,
            height: h,
            decoration: BoxDecoration(
              color: AppColors.light,
              borderRadius: BorderRadius.circular(Radii.sm),
            ),
            child: GestureDetector(
              // Start the line where the finger went down, not where the
              // drag was recognised.
              dragStartBehavior: DragStartBehavior.down,
              onPanStart: (d) {
                final i = cellAt(d.localPosition);
                if (i != null) session.dragStart(i);
              },
              onPanUpdate: (d) {
                final i = cellAt(d.localPosition);
                if (i != null) session.dragUpdate(i);
              },
              onPanEnd: (_) => session.dragEnd(),
              child: CustomPaint(
                painter: _MarksPainter(
                  g: g,
                  cell: cell,
                  preview: preview,
                  hinted: session.hinted,
                ),
                child: Stack(
                  children: [
                    for (var i = 0; i < g.grid.length; i++)
                      Positioned(
                        left: (i % g.cols) * cell,
                        top: (i ~/ g.cols) * cell,
                        width: cell,
                        height: cell,
                        child: Semantics(
                          button: true,
                          label:
                              '${g.grid[i]}, row ${i ~/ g.cols + 1}, '
                              'column ${i % g.cols + 1}',
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => session.tapCell(i),
                            child: Center(
                              child: ExcludeSemantics(
                                child: Text(
                                  g.grid[i],
                                  style: TextStyle(
                                    fontSize: cell * 0.5,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF22302A),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MarksPainter extends CustomPainter {
  _MarksPainter({
    required this.g,
    required this.cell,
    required this.preview,
    required this.hinted,
  });
  final WordSearch g;
  final double cell;
  final List<int> preview;
  final int? hinted;

  Offset _centre(int i) =>
      Offset((i % g.cols + 0.5) * cell, (i ~/ g.cols + 0.5) * cell);

  void _capsule(Canvas canvas, int a, int b, Color colour) {
    canvas.drawLine(
      _centre(a),
      _centre(b),
      Paint()
        ..color = colour
        ..strokeWidth = cell * 0.78
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (var k = 0; k < g.found.length; k++) {
      final cells = g.cellsOf(g.words[g.found[k]]);
      _capsule(
        canvas,
        cells.first,
        cells.last,
        _found[k % _found.length].withValues(alpha: 0.45),
      );
    }
    if (hinted != null) {
      canvas.drawCircle(
        _centre(hinted!),
        cell * 0.42,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = AppColors.gold,
      );
    }
    if (preview.isNotEmpty) {
      _capsule(
        canvas,
        preview.first,
        preview.last,
        AppColors.emerald.withValues(alpha: 0.35),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MarksPainter old) => true;
}
