import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/game_module.dart';
import '../shared/two_player_session.dart';
import 'logic/connect_four_engine.dart';

class ConnectFourModule extends GameModule {
  const ConnectFourModule();

  @override
  GameMeta get meta => const GameMeta(
    id: 'connect_four',
    name: 'Connect Four',
    tagline: 'Drop discs, line up four',
    description:
        'Take turns dropping discs into a seven-column rack. Discs fall to '
        'the lowest free space. Line up four of your colour across, down or '
        'diagonally before your opponent does.',
    category: GameCategory.board,
    icon: Icons.view_column_rounded,
    accent: Color(0xFFC9A13B),
    minPlayers: 2,
    maxPlayers: 2,
    scoreLabel: 'Wins',
    instructions: [
      'Tap a column to drop a disc into it.',
      'Four in a row in any direction wins.',
      'Block your opponent when they have three lined up.',
      'Undo takes back your last move.',
    ],
  );

  @override
  GameSession createSession(GameLaunch launch) => ConnectFourSession(launch);
}

class ConnectFourSession extends TwoPlayerSession<ConnectFour> {
  ConnectFourSession(super.launch, {int? seed}) : _rng = math.Random(seed);

  final math.Random _rng;

  (int, double) get _level => switch (launch.difficulty) {
    Difficulty.easy => (2, 0.3),
    Difficulty.medium => (4, 0.08),
    Difficulty.hard => (6, 0),
  };

  @override
  ConnectFour create() => ConnectFour();

  @override
  ConnectFour? decode(Map<String, Object?> json) => ConnectFour.fromJson(json);

  @override
  Map<String, Object?> encode(ConnectFour position) => position.toJson();

  @override
  int turnOf(ConnectFour position) => position.turn;

  @override
  bool isOver(ConnectFour position) => position.isOver;

  @override
  int? winnerOf(ConnectFour position) => position.winner;

  @override
  String sideName(int side) => side == 0 ? 'Green' : 'Gold';

  @override
  Future<void> computerMove() async {
    final (depth, noise) = _level;
    final c = p.bestColumn(depth: depth, noise: noise, rng: _rng);
    play(() => p.drop(c));
  }

  void tapColumn(int c) {
    if (!canHumanMove || !p.canDrop(c)) return;
    play(() => p.drop(c));
  }

  @override
  Widget buildView(BuildContext context) => _Rack(session: this);
}

/// The board stays a dark frame in both themes, so the holes and both
/// colours of disc always stand out.
Color get _boardFace =>
    AppColors.isDark ? AppColors.card : const Color(0xFF34453C);

Color _discColor(int side) => side == 0 ? AppColors.emerald : AppColors.gold;

class _Rack extends StatelessWidget {
  const _Rack({required this.session});
  final ConnectFourSession session;

  @override
  Widget build(BuildContext context) {
    const rows = ConnectFour.rows, cols = ConnectFour.cols;
    return LayoutBuilder(
      builder: (context, c) {
        // The rack keeps its 7:6 shape and fills the space it has.
        final cell = math.min(
          (c.maxWidth - 28) / cols,
          (c.maxHeight - 28) / rows,
        );
        final w = cell * cols, h = cell * rows;
        return Center(
          child: ValueListenableBuilder<int>(
            valueListenable: session.revision,
            builder: (context, _, _) {
              final g = session.p;
              final line = g.winningLine;
              return Container(
                width: w + 16,
                height: h + 16,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: _boardFace,
                  borderRadius: BorderRadius.circular(Radii.md),
                  border: Border.all(color: AppColors.cardHigh, width: 2),
                ),
                child: Stack(
                  clipBehavior: Clip.hardEdge,
                  children: [
                    // Seen through the empty holes.
                    Positioned.fill(
                      child: ColoredBox(color: AppColors.background),
                    ),
                    for (var i = 0; i < rows * cols; i++)
                      if (g.cells[i] >= 0)
                        _Disc(
                          key: ValueKey('disc$i'),
                          cell: cell,
                          row: i ~/ cols,
                          col: i % cols,
                          side: g.cells[i],
                          winning: line?.contains(i) ?? false,
                          dim: line != null && !line.contains(i),
                        ),
                    // The rack face with holes, drawn above the discs.
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(painter: _RackPainter(cell)),
                      ),
                    ),
                    Row(
                      children: [
                        for (var col = 0; col < cols; col++)
                          SizedBox(
                            width: cell,
                            height: h,
                            child: Semantics(
                              button: g.canDrop(col),
                              label:
                                  'Column ${col + 1}'
                                  '${g.canDrop(col) ? '' : ', full'}',
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => session.tapColumn(col),
                              ),
                            ),
                          ),
                      ],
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

class _Disc extends StatelessWidget {
  const _Disc({
    super.key,
    required this.cell,
    required this.row,
    required this.col,
    required this.side,
    required this.winning,
    required this.dim,
  });
  final double cell;
  final int row;
  final int col;
  final int side;
  final bool winning;
  final bool dim;

  @override
  Widget build(BuildContext context) {
    // Falls from above the rack; longer drops take a little longer.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: -1.0 - row, end: 0),
      duration: Duration(milliseconds: 220 + row * 45),
      curve: Curves.easeInQuad,
      builder: (context, dy, child) => Positioned(
        left: col * cell,
        top: (row + dy) * cell,
        width: cell,
        height: cell,
        child: child!,
      ),
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: dim ? 0.4 : 1,
        child: Padding(
          padding: EdgeInsets.all(cell * 0.1),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                center: const Alignment(-0.3, -0.35),
                colors: [
                  Color.lerp(_discColor(side), Colors.white, 0.25)!,
                  _discColor(side),
                ],
              ),
              border: winning
                  ? Border.all(color: AppColors.light, width: cell * 0.07)
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

class _RackPainter extends CustomPainter {
  _RackPainter(this.cell);
  final double cell;

  @override
  void paint(Canvas canvas, Size size) {
    final face = Path()..addRect(Offset.zero & size);
    final holes = Path();
    for (var r = 0; r < ConnectFour.rows; r++) {
      for (var c = 0; c < ConnectFour.cols; c++) {
        holes.addOval(
          Rect.fromCircle(
            center: Offset((c + 0.5) * cell, (r + 0.5) * cell),
            radius: cell * 0.4,
          ),
        );
      }
    }
    canvas.drawPath(
      Path.combine(PathOperation.difference, face, holes),
      Paint()..color = _boardFace,
    );
    // A faint rim so empty holes read as holes.
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = AppColors.background.withValues(alpha: 0.7);
    for (var r = 0; r < ConnectFour.rows; r++) {
      for (var c = 0; c < ConnectFour.cols; c++) {
        canvas.drawCircle(
          Offset((c + 0.5) * cell, (r + 0.5) * cell),
          cell * 0.4,
          rim,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RackPainter old) => old.cell != cell;
}
