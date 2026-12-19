import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/game_module.dart';
import '../shared/two_player_session.dart';
import 'logic/reversi_engine.dart';

class ReversiModule extends GameModule {
  const ReversiModule();

  @override
  GameMeta get meta => const GameMeta(
    id: 'reversi',
    name: 'Reversi',
    tagline: 'Outflank and flip',
    description:
        'Place a disc so that it traps a straight line of your opponent\'s '
        'discs between it and another of yours. Every trapped disc flips to '
        'your colour. When neither side can move, the most discs wins.',
    category: GameCategory.board,
    icon: Icons.contrast_rounded,
    accent: Color(0xFF3F7D5E),
    minPlayers: 2,
    maxPlayers: 2,
    scoreLabel: 'Wins',
    instructions: [
      'Dark moves first. Dots show where you may play.',
      'A move must trap at least one opposing disc.',
      'If you have no legal move, your turn is skipped.',
      'Corners can never be flipped: they are worth fighting for.',
    ],
  );

  @override
  GameSession createSession(GameLaunch launch) => ReversiSession(launch);
}

class ReversiSession extends TwoPlayerSession<Reversi> {
  ReversiSession(super.launch, {int? seed}) : _rng = math.Random(seed);

  final math.Random _rng;

  @override
  Reversi create() => Reversi();

  @override
  Reversi? decode(Map<String, Object?> json) => Reversi.fromJson(json);

  @override
  Map<String, Object?> encode(Reversi position) => position.toJson();

  @override
  int turnOf(Reversi position) => position.turn;

  @override
  bool isOver(Reversi position) => position.isOver;

  @override
  int? winnerOf(Reversi position) => position.winner;

  @override
  String sideName(int side) => side == 0 ? 'Dark' : 'Light';

  @override
  String? statusLine() => 'Dark ${p.count(0)}  ·  Light ${p.count(1)}';

  @override
  String? endMessage(int? winner) =>
      'Final count: Dark ${p.count(0)}, Light ${p.count(1)}';

  @override
  Future<void> computerMove() async {
    final (depth, noise) = switch (launch.difficulty) {
      Difficulty.easy => (1, 0.35),
      Difficulty.medium => (3, 0.05),
      Difficulty.hard => (4, 0.0),
    };
    final m = p.bestMove(depth: depth, noise: noise, rng: _rng);
    _announcePass(() => play(() => p.play(m)));
  }

  /// Runs [move] and tells the players when someone had to pass.
  void _announcePass(void Function() move) {
    move();
    if (p.passed && !p.isOver) {
      final skipped = 1 - p.turn;
      emit(
        GameNotice(
          vsComputer
              ? (skipped == 0
                    ? 'No move for you: turn passes'
                    : 'Computer has no move: your turn again')
              : '${sideName(skipped)} has no move: turn passes',
        ),
      );
    }
  }

  void tapCell(int i) {
    if (!canHumanMove || p.flipsFor(i).isEmpty) return;
    _announcePass(() => play(() => p.play(i)));
  }

  @override
  Widget buildView(BuildContext context) => _Board(session: this);
}

class _Board extends StatelessWidget {
  const _Board({required this.session});
  final ReversiSession session;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final side = math.min(c.maxWidth, c.maxHeight) - 24;
        final cell = side / 8;
        return Center(
          child: ValueListenableBuilder<int>(
            valueListenable: session.revision,
            builder: (context, _, _) {
              final g = session.p;
              final hints = session.canHumanMove
                  ? g.legalMoves().toSet()
                  : const <int>{};
              return Container(
                width: side,
                height: side,
                decoration: BoxDecoration(
                  color: const Color(0xFF2E6B4F),
                  borderRadius: BorderRadius.circular(Radii.sm),
                  border: Border.all(color: AppColors.cardHigh, width: 3),
                ),
                child: CustomPaint(
                  painter: _LinesPainter(),
                  child: Stack(
                    children: [
                      for (var i = 0; i < 64; i++)
                        Positioned(
                          left: (i % 8) * (side - 6) / 8,
                          top: (i ~/ 8) * (side - 6) / 8,
                          width: (side - 6) / 8,
                          height: (side - 6) / 8,
                          child: Semantics(
                            button: hints.contains(i),
                            label:
                                'Row ${i ~/ 8 + 1}, column ${i % 8 + 1}, '
                                '${g.cells[i] < 0 ? (hints.contains(i) ? 'legal move' : 'empty') : session.sideName(g.cells[i])}',
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => session.tapCell(i),
                              child: g.cells[i] >= 0
                                  ? _Disc(
                                      key: ValueKey('d$i'),
                                      side: g.cells[i],
                                      last: g.lastMove == i,
                                      size: cell,
                                    )
                                  : hints.contains(i)
                                  ? Center(
                                      child: Container(
                                        width: cell * 0.22,
                                        height: cell * 0.22,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: AppColors.light.withValues(
                                            alpha: 0.35,
                                          ),
                                        ),
                                      ),
                                    )
                                  : const SizedBox.expand(),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _LinesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Colors.black.withValues(alpha: 0.25)
      ..strokeWidth = 1;
    final step = size.width / 8;
    for (var k = 1; k < 8; k++) {
      canvas.drawLine(Offset(k * step, 0), Offset(k * step, size.height), p);
      canvas.drawLine(Offset(0, k * step), Offset(size.width, k * step), p);
    }
  }

  @override
  bool shouldRepaint(covariant _LinesPainter old) => false;
}

class _Disc extends StatelessWidget {
  const _Disc({
    super.key,
    required this.side,
    required this.last,
    required this.size,
  });
  final int side;
  final bool last;
  final double size;

  static const _dark = Color(0xFF15201C);
  static Color get _light => AppColors.light;

  @override
  Widget build(BuildContext context) {
    // A flip turns the disc edge-on and back with the new colour showing.
    return TweenAnimationBuilder<double>(
      tween: Tween(end: side.toDouble()),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeInOut,
      builder: (context, t, _) {
        final colour = t < 0.5 ? _dark : _light;
        final squash = (math.cos(t * math.pi)).abs().clamp(0.08, 1.0);
        return Center(
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.diagonal3Values(squash, 1, 1),
            child: Container(
              width: size * 0.78,
              height: size * 0.78,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: colour,
                border: last
                    ? Border.all(color: AppColors.gold, width: size * 0.06)
                    : null,
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x55000000),
                    blurRadius: 3,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
