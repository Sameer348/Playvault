import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/game_module.dart';
import '../shared/two_player_session.dart';
import 'logic/checkers_engine.dart';

class CheckersModule extends GameModule {
  const CheckersModule();

  @override
  GameMeta get meta => const GameMeta(
    id: 'checkers',
    name: 'Checkers',
    tagline: 'Jump, capture, crown',
    description:
        'Move your pieces diagonally forward and jump over your opponent to '
        'capture. Captures are compulsory and a jump keeps going while it '
        'can. Reach the far row to crown a king that moves both ways.',
    category: GameCategory.board,
    icon: Icons.blur_circular_rounded,
    accent: Color(0xFFB0573F),
    minPlayers: 2,
    maxPlayers: 2,
    scoreLabel: 'Wins',
    instructions: [
      'Tap one of your pieces, then a highlighted square.',
      'If you can capture, you must.',
      'For a double jump, tap each landing square in turn.',
      'A player with no pieces or no moves loses.',
      '80 moves in a row without a capture or a man moving is a draw.',
    ],
  );

  @override
  GameSession createSession(GameLaunch launch) => CheckersSession(launch);
}

class CheckersSession extends TwoPlayerSession<Checkers> {
  CheckersSession(super.launch, {int? seed}) : _rng = math.Random(seed);

  final math.Random _rng;

  /// Squares picked so far for the human's move (piece first).
  final List<int> picked = [];

  /// Counts moves so each move's slide animation runs once.
  int moveNo = 0;

  @override
  Checkers create() => Checkers();

  @override
  Checkers? decode(Map<String, Object?> json) => Checkers.fromJson(json);

  @override
  Map<String, Object?> encode(Checkers position) => position.toJson();

  @override
  int turnOf(Checkers position) => position.turn;

  @override
  bool isOver(Checkers position) => position.isOver;

  @override
  int? winnerOf(Checkers position) => position.winner;

  @override
  String sideName(int side) => side == 0 ? 'Red' : 'Cream';

  @override
  String? statusLine() => 'Red ${p.count(0)}  ·  Cream ${p.count(1)}';

  @override
  void onPositionReplaced() => picked.clear();

  @override
  Future<void> computerMove() async {
    final (depth, noise) = switch (launch.difficulty) {
      Difficulty.easy => (2, 0.3),
      Difficulty.medium => (4, 0.05),
      Difficulty.hard => (6, 0.0),
    };
    final m = p.bestMove(depth: depth, noise: noise, rng: _rng);
    _commit(m);
  }

  void _commit(CheckersMove m) {
    picked.clear();
    moveNo++;
    play(() => p.apply(m));
  }

  /// Moves still possible given the squares picked so far.
  List<CheckersMove> get candidates {
    if (picked.isEmpty) return const [];
    return p.legalMoves().where((m) {
      if (m.path.length < picked.length) return false;
      for (var k = 0; k < picked.length; k++) {
        if (m.path[k] != picked[k]) return false;
      }
      return true;
    }).toList();
  }

  /// Next squares the human can tap to continue the move.
  Set<int> get targets => {
    for (final m in candidates)
      if (m.path.length > picked.length) m.path[picked.length],
  };

  /// Pieces that can move now (all of them must capture, if any can).
  Set<int> get movable =>
      canHumanMove ? {for (final m in p.legalMoves()) m.from} : const {};

  void tapSquare(int i) {
    if (!canHumanMove) return;
    final v = p.cells[i];
    // Picking (or switching to) a piece of your own.
    if (v >= 0 && Checkers.sideOf(v) == p.turn && picked.length <= 1) {
      if (movable.contains(i)) {
        picked
          ..clear()
          ..add(i);
      } else {
        picked.clear();
        if (p.legalMoves().first.isCapture) {
          emit(const GameNotice('A capture is available: you must take it'));
        }
      }
      refresh();
      return;
    }
    if (!targets.contains(i)) return;
    picked.add(i);
    final done = candidates.where((m) => m.path.length == picked.length);
    if (done.isNotEmpty) {
      _commit(done.first);
    } else {
      refresh();
    }
  }

  @override
  Widget buildView(BuildContext context) => _Board(session: this);
}

class _Board extends StatelessWidget {
  const _Board({required this.session});
  final CheckersSession session;

  static const _darkSq = Color(0xFF2F4A3C);
  static const _lightSq = Color(0xFFD9CFB8);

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
              final targets = session.targets;
              final movable = session.movable;
              final last = g.lastMove;
              return ClipRRect(
                borderRadius: BorderRadius.circular(Radii.sm),
                child: SizedBox.square(
                  dimension: side,
                  child: Stack(
                    children: [
                      for (var i = 0; i < 64; i++)
                        Positioned(
                          left: (i % 8) * cell,
                          top: (i ~/ 8) * cell,
                          width: cell,
                          height: cell,
                          child: Semantics(
                            button: targets.contains(i) || movable.contains(i),
                            label: _label(g, i, targets),
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => session.tapSquare(i),
                              child: Container(
                                color: Checkers.isDark(i)
                                    ? (last != null && last.contains(i)
                                          ? Color.lerp(
                                              _darkSq,
                                              AppColors.gold,
                                              0.22,
                                            )
                                          : _darkSq)
                                    : _lightSq,
                                child: targets.contains(i)
                                    ? Center(
                                        child: Container(
                                          width: cell * 0.3,
                                          height: cell * 0.3,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: AppColors.emerald,
                                          ),
                                        ),
                                      )
                                    : null,
                              ),
                            ),
                          ),
                        ),
                      for (var i = 0; i < 64; i++)
                        if (g.cells[i] >= 0)
                          _SlidingPiece(
                            key: ValueKey(
                              last != null && last.last == i
                                  ? 'm${session.moveNo}'
                                  : 'p$i',
                            ),
                            path: last != null && last.last == i ? last : [i],
                            cell: cell,
                            child: _Piece(
                              value: g.cells[i],
                              size: cell,
                              selected:
                                  session.picked.isNotEmpty &&
                                  session.picked.first == i,
                              hint:
                                  movable.contains(i) && session.picked.isEmpty,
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

  String _label(Checkers g, int i, Set<int> targets) {
    final where = 'Row ${i ~/ 8 + 1}, column ${i % 8 + 1}';
    final v = g.cells[i];
    if (v >= 0) {
      return '$where, ${session.sideName(Checkers.sideOf(v))} '
          '${Checkers.isKing(v) ? 'king' : 'piece'}';
    }
    return targets.contains(i) ? '$where, move here' : '$where, empty';
  }
}

/// Slides a piece along the squares of the last move, then stays put.
class _SlidingPiece extends StatelessWidget {
  const _SlidingPiece({
    super.key,
    required this.path,
    required this.cell,
    required this.child,
  });
  final List<int> path;
  final double cell;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    Offset at(int s) => Offset((s % 8) * cell, (s ~/ 8) * cell);
    final legs = path.length - 1;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: legs == 0 ? 1 : 0, end: 1),
      duration: Duration(milliseconds: 200 * math.max(legs, 1)),
      curve: Curves.easeInOut,
      builder: (context, t, child) {
        var pos = at(path.last);
        if (legs > 0 && t < 1) {
          final x = t * legs;
          final k = x.floor().clamp(0, legs - 1);
          pos = Offset.lerp(at(path[k]), at(path[k + 1]), x - k)!;
        }
        return Positioned(
          left: pos.dx,
          top: pos.dy,
          width: cell,
          height: cell,
          child: IgnorePointer(child: child),
        );
      },
      child: child,
    );
  }
}

class _Piece extends StatelessWidget {
  const _Piece({
    required this.value,
    required this.size,
    required this.selected,
    required this.hint,
  });
  final int value;
  final double size;
  final bool selected;
  final bool hint;

  @override
  Widget build(BuildContext context) {
    final red = Checkers.sideOf(value) == 0;
    final base = red ? const Color(0xFFC0503A) : const Color(0xFFEDE3CC);
    return AnimatedScale(
      scale: selected ? 1.1 : 1,
      duration: const Duration(milliseconds: 140),
      child: Center(
        child: Container(
          width: size * 0.78,
          height: size * 0.78,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              center: const Alignment(-0.3, -0.35),
              colors: [Color.lerp(base, Colors.white, 0.2)!, base],
            ),
            border: Border.all(
              color: selected
                  ? AppColors.emerald
                  : hint
                  ? AppColors.gold.withValues(alpha: 0.8)
                  : Colors.black.withValues(alpha: 0.25),
              width: selected || hint ? size * 0.06 : 1.5,
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x66000000),
                blurRadius: 4,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Checkers.isKing(value)
              ? Icon(
                  Icons.workspace_premium_rounded,
                  size: size * 0.42,
                  color: red ? AppColors.light : const Color(0xFF8A6A2A),
                )
              : null,
        ),
      ),
    );
  }
}
