import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/game_module.dart';
import '../shared/two_player_session.dart';
import 'logic/dots_engine.dart';

class DotsBoxesModule extends GameModule {
  const DotsBoxesModule();

  @override
  GameMeta get meta => const GameMeta(
    id: 'dots_boxes',
    name: 'Dots and Boxes',
    tagline: 'Close a box, take another turn',
    description:
        'Take turns drawing a line between two neighbouring dots. Draw the '
        'fourth side of a box to claim it and go again. When every box is '
        'claimed, whoever has more wins.',
    category: GameCategory.board,
    icon: Icons.crop_square_rounded,
    accent: Color(0xFF6C8F4E),
    minPlayers: 2,
    maxPlayers: 2,
    scoreLabel: 'Wins',
    variants: ['4 × 4', '3 × 3', '5 × 5'],
    variantLabel: 'Boxes',
    instructions: [
      'Tap between two dots to draw a line.',
      'Closing a box claims it and gives you another turn.',
      'Avoid drawing the third side of a box: your opponent takes it.',
      'Late in the game, give away the shortest chain you can.',
    ],
  );

  @override
  GameSession createSession(GameLaunch launch) => DotsBoxesSession(launch);
}

class DotsBoxesSession extends TwoPlayerSession<DotsBoxes> {
  DotsBoxesSession(super.launch, {int? seed}) : _rng = math.Random(seed);

  final math.Random _rng;

  int get size => switch (launch.variant) {
    1 => 3,
    2 => 5,
    _ => 4,
  };

  @override
  DotsBoxes create() => DotsBoxes(size, size);

  @override
  DotsBoxes? decode(Map<String, Object?> json) => DotsBoxes.fromJson(json);

  @override
  Map<String, Object?> encode(DotsBoxes position) => position.toJson();

  @override
  int turnOf(DotsBoxes position) => position.turn;

  @override
  bool isOver(DotsBoxes position) => position.isOver;

  @override
  int? winnerOf(DotsBoxes position) => position.winner;

  @override
  String sideName(int side) => side == 0 ? 'Green' : 'Gold';

  @override
  String? statusLine() => vsComputer
      ? 'You ${p.score(0)}  ·  Computer ${p.score(1)}'
      : 'Green ${p.score(0)}  ·  Gold ${p.score(1)}';

  @override
  String? endMessage(int? winner) => '${p.score(0)} – ${p.score(1)} boxes';

  @override
  Future<void> computerMove() async {
    final level = switch (launch.difficulty) {
      Difficulty.easy => 0,
      Difficulty.medium => 1,
      Difficulty.hard => 2,
    };
    final l = p.chooseLine(level: level, rng: _rng);
    play(() => p.play(l));
  }

  void tapLine(int line) {
    if (!canHumanMove || p.lines[line] >= 0) return;
    play(() => p.play(line));
  }

  @override
  Widget buildView(BuildContext context) => _Board(session: this);
}

Color _side(int s) => s == 0 ? AppColors.emerald : AppColors.gold;

class _Board extends StatelessWidget {
  const _Board({required this.session});
  final DotsBoxesSession session;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final g0 = session.p;
        // Room around the board so tap strips on the outer lines stay
        // inside it (touches outside a widget's box are ignored).
        final avail = math.min(c.maxWidth, c.maxHeight) - 16;
        final side = avail * g0.w / (g0.w + 0.45);
        final cell = side / g0.w;
        final thick = math.max(cell * 0.42, 30.0);
        final m = thick / 2;
        return Center(
          child: ValueListenableBuilder<int>(
            valueListenable: session.revision,
            builder: (context, _, _) {
              final g = session.p;
              return SizedBox.square(
                dimension: side + thick,
                child: Stack(
                  children: [
                    Positioned(
                      left: m,
                      top: m,
                      width: side,
                      height: side,
                      child: CustomPaint(painter: _Painter(g, cell)),
                    ),
                    for (var l = 0; l < g.lines.length; l++)
                      if (g.lines[l] < 0) _target(g, l, cell, thick, m),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _target(DotsBoxes g, int l, double cell, double thick, double m) {
    final (r, c) = g.rc(l);
    final horizontal = g.isHorizontal(l);
    final rect = horizontal
        ? Rect.fromLTWH(
            c * cell + cell * 0.18,
            r * cell - thick / 2,
            cell * 0.64,
            thick,
          )
        : Rect.fromLTWH(
            c * cell - thick / 2,
            r * cell + cell * 0.18,
            thick,
            cell * 0.64,
          );
    return Positioned.fromRect(
      rect: rect.shift(Offset(m, m)),
      child: Semantics(
        button: true,
        label:
            '${horizontal ? 'Horizontal' : 'Vertical'} line, '
            'row ${r + 1}, column ${c + 1}',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => session.tapLine(l),
        ),
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.g, this.cell);
  final DotsBoxes g;
  final double cell;

  @override
  void paint(Canvas canvas, Size size) {
    // Claimed boxes.
    for (var b = 0; b < g.boxes.length; b++) {
      if (g.boxes[b] < 0) continue;
      final r = b ~/ g.w, c = b % g.w;
      final rect = Rect.fromLTWH(c * cell, r * cell, cell, cell).deflate(4);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(6)),
        Paint()..color = _side(g.boxes[b]).withValues(alpha: 0.28),
      );
      canvas.drawCircle(
        rect.center,
        cell * 0.12,
        Paint()..color = _side(g.boxes[b]),
      );
    }
    // Empty slots, faintly, then drawn lines.
    for (var l = 0; l < g.lines.length; l++) {
      final (r, c) = g.rc(l);
      final a = Offset(c * cell, r * cell);
      final b = g.isHorizontal(l) ? a + Offset(cell, 0) : a + Offset(0, cell);
      final drawn = g.lines[l] >= 0;
      canvas.drawLine(
        a,
        b,
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = drawn ? math.max(cell * 0.09, 5) : 2
          ..color = drawn
              ? (l == g.last
                    ? Color.lerp(_side(g.lines[l]), Colors.white, 0.35)!
                    : _side(g.lines[l]))
              : AppColors.textMuted.withValues(alpha: 0.18),
      );
    }
    final dot = Paint()..color = AppColors.text;
    for (var r = 0; r <= g.h; r++) {
      for (var c = 0; c <= g.w; c++) {
        canvas.drawCircle(
          Offset(c * cell, r * cell),
          math.max(cell * 0.06, 4),
          dot,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _Painter old) => true;
}
