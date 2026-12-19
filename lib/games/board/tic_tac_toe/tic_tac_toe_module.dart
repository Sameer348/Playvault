import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/game_module.dart';
import '../shared/two_player_session.dart';
import 'logic/tic_tac_toe_engine.dart';

class TicTacToeModule extends GameModule {
  const TicTacToeModule();

  @override
  GameMeta get meta => const GameMeta(
    id: 'tic_tac_toe',
    name: 'Tic-Tac-Toe',
    tagline: 'Three in a row, the classic way',
    description:
        'Take turns placing X and O. The first to complete a full row, '
        'column or diagonal wins. Play the computer or a friend on the same '
        'device. The 4 × 4 board needs four in a row.',
    category: GameCategory.board,
    icon: Icons.tag_rounded,
    accent: Color(0xFF4E8F73),
    minPlayers: 2,
    maxPlayers: 2,
    scoreLabel: 'Wins',
    variants: ['3 × 3', '4 × 4'],
    variantLabel: 'Board',
    instructions: [
      'Tap an empty square to place your mark. X goes first.',
      'Complete a full line to win.',
      'Hard computer never loses on 3 × 3: aim for a draw!',
      'Undo takes back your last move.',
    ],
  );

  @override
  GameSession createSession(GameLaunch launch) => TicTacToeSession(launch);
}

class TicTacToeSession extends TwoPlayerSession<TicTacToe> {
  TicTacToeSession(super.launch, {int? seed})
    : _ai = TicTacToeAi(
        seed: seed,
        skill: switch (launch.difficulty) {
          Difficulty.easy => 0.35,
          Difficulty.medium => 0.75,
          Difficulty.hard => 1,
        },
      );

  final TicTacToeAi _ai;

  @override
  TicTacToe create() => TicTacToe(launch.variant == 1 ? 4 : 3);

  @override
  TicTacToe? decode(Map<String, Object?> json) => TicTacToe.fromJson(json);

  @override
  Map<String, Object?> encode(TicTacToe position) => position.toJson();

  @override
  int turnOf(TicTacToe position) => position.turn;

  @override
  bool isOver(TicTacToe position) => position.isOver;

  @override
  int? winnerOf(TicTacToe position) => position.winner;

  @override
  String sideName(int side) => side == 0 ? 'X' : 'O';

  @override
  Future<void> computerMove() async {
    final i = _ai.choose(p);
    play(() => p.place(i));
  }

  void tapCell(int i) {
    if (!canHumanMove || p.cells[i] >= 0) return;
    play(() => p.place(i));
  }

  @override
  Widget buildView(BuildContext context) => _Board(session: this);
}

class _Board extends StatelessWidget {
  const _Board({required this.session});
  final TicTacToeSession session;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final side = math.min(c.maxWidth, c.maxHeight) - 32;
        return Center(
          child: ValueListenableBuilder<int>(
            valueListenable: session.revision,
            builder: (context, _, _) {
              final g = session.p;
              final n = g.n;
              final cell = side / n;
              final line = g.winningLine;
              return SizedBox.square(
                dimension: side,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: CustomPaint(painter: _GridPainter(n)),
                    ),
                    for (var i = 0; i < n * n; i++)
                      Positioned(
                        left: (i % n) * cell,
                        top: (i ~/ n) * cell,
                        width: cell,
                        height: cell,
                        child: Semantics(
                          button: g.cells[i] < 0,
                          label:
                              'Row ${i ~/ n + 1}, column ${i % n + 1}, '
                              '${g.cells[i] < 0 ? 'empty' : session.sideName(g.cells[i])}',
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => session.tapCell(i),
                            child: g.cells[i] < 0
                                ? const SizedBox.expand()
                                : _Mark(
                                    key: ValueKey('$i:${g.cells[i]}'),
                                    side: g.cells[i],
                                    highlight: line?.contains(i) ?? false,
                                    dim: line != null && !line.contains(i),
                                  ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _GridPainter extends CustomPainter {
  _GridPainter(this.n);
  final int n;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = AppColors.textMuted.withValues(alpha: 0.35)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    final cell = size.width / n;
    for (var k = 1; k < n; k++) {
      canvas.drawLine(
        Offset(k * cell, 8),
        Offset(k * cell, size.height - 8),
        p,
      );
      canvas.drawLine(Offset(8, k * cell), Offset(size.width - 8, k * cell), p);
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter old) => old.n != n;
}

class _Mark extends StatelessWidget {
  const _Mark({
    super.key,
    required this.side,
    required this.highlight,
    required this.dim,
  });
  final int side;
  final bool highlight;
  final bool dim;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 260),
    curve: Curves.easeOutCubic,
    builder: (context, t, _) => AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: dim ? 0.35 : 1,
      child: CustomPaint(painter: _MarkPainter(side, t, highlight)),
    ),
  );
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.side, this.t, this.highlight);
  final int side;
  final double t;
  final bool highlight;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide * 0.3;
    if (highlight) {
      canvas.drawCircle(
        c,
        size.shortestSide * 0.44,
        Paint()..color = AppColors.emerald.withValues(alpha: 0.18),
      );
    }
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.shortestSide * 0.1
      ..strokeCap = StrokeCap.round
      ..color = side == 0 ? AppColors.emerald : AppColors.gold;
    if (side == 0) {
      // Two strokes drawn one after the other.
      final a = (t * 2).clamp(0.0, 1.0), b = (t * 2 - 1).clamp(0.0, 1.0);
      final s1 = c + Offset(-r, -r), e1 = c + Offset(r, r);
      final s2 = c + Offset(r, -r), e2 = c + Offset(-r, r);
      canvas.drawLine(s1, Offset.lerp(s1, e1, a)!, p);
      if (b > 0) canvas.drawLine(s2, Offset.lerp(s2, e2, b)!, p);
    } else {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        -math.pi / 2,
        2 * math.pi * t,
        false,
        p,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MarkPainter old) =>
      old.t != t || old.highlight != highlight;
}
