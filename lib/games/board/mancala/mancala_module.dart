import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/game_module.dart';
import '../shared/two_player_session.dart';
import 'logic/mancala_engine.dart';

class MancalaModule extends GameModule {
  const MancalaModule();

  @override
  GameMeta get meta => const GameMeta(
    id: 'mancala',
    name: 'Mancala',
    tagline: 'Sow seeds, fill your store',
    description:
        'An ancient counting game. Pick up all the seeds in one of your pits '
        'and sow them one by one around the board. Land in your store for '
        'another turn, or in an empty pit of yours to capture. The fuller '
        'store wins.',
    category: GameCategory.board,
    icon: Icons.scatter_plot_outlined,
    accent: Color(0xFF9A6B3F),
    minPlayers: 2,
    maxPlayers: 2,
    scoreLabel: 'Wins',
    variants: ['4 seeds', '3 seeds', '6 seeds'],
    variantLabel: 'Seeds per pit',
    instructions: [
      'Your pits are the bottom row; your store is on the right.',
      'Tap a pit to sow its seeds counter-clockwise.',
      'Last seed in your store: play again.',
      'Last seed in an empty pit of yours: capture it and the pit opposite.',
      'When a side is empty, the game ends.',
    ],
  );

  @override
  GameSession createSession(GameLaunch launch) => MancalaSession(launch);
}

class MancalaSession extends TwoPlayerSession<Mancala> {
  MancalaSession(super.launch, {int? seed}) : _rng = math.Random(seed);

  final math.Random _rng;

  @override
  Mancala create() => Mancala(
    seeds: switch (launch.variant) {
      1 => 3,
      2 => 6,
      _ => 4,
    },
  );

  @override
  Mancala? decode(Map<String, Object?> json) => Mancala.fromJson(json);

  @override
  Map<String, Object?> encode(Mancala position) => position.toJson();

  @override
  int turnOf(Mancala position) => position.turn;

  @override
  bool isOver(Mancala position) => position.isOver;

  @override
  int? winnerOf(Mancala position) => position.winner;

  @override
  String sideName(int side) => side == 0 ? 'South' : 'North';

  @override
  String? statusLine() => vsComputer
      ? 'You ${p.store(0)}  ·  Computer ${p.store(1)}'
      : 'South ${p.store(0)}  ·  North ${p.store(1)}';

  @override
  String? endMessage(int? winner) {
    final (a, b) = p.totals;
    return '$a – $b seeds';
  }

  @override
  Future<void> computerMove() async {
    final (depth, noise) = switch (launch.difficulty) {
      Difficulty.easy => (1, 0.4),
      Difficulty.medium => (4, 0.05),
      Difficulty.hard => (8, 0.0),
    };
    final m = p.bestMove(depth: depth, noise: noise, rng: _rng);
    _sow(m);
  }

  void _sow(int pit) {
    final mover = p.turn;
    play(() => p.play(pit));
    if (!p.isOver && p.turn == mover && p.last == Mancala.storeOf(mover)) {
      emit(
        GameNotice(
          vsComputer
              ? (mover == 0 ? 'In your store: go again' : 'Computer goes again')
              : '${sideName(mover)} goes again',
        ),
      );
    }
  }

  void tapPit(int pit) {
    if (!canHumanMove || !p.legalMoves().contains(pit)) return;
    _sow(pit);
  }

  @override
  Widget buildView(BuildContext context) => _Board(session: this);
}

class _Board extends StatelessWidget {
  const _Board({required this.session});
  final MancalaSession session;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        // Eight columns (store, six pits, store) by two rows.
        final cell = math.min((c.maxWidth - 40) / 8, (c.maxHeight - 40) / 2.4);
        final w = cell * 8, h = cell * 2.2;
        return Center(
          child: ValueListenableBuilder<int>(
            valueListenable: session.revision,
            builder: (context, _, _) {
              final g = session.p;
              final legal = session.canHumanMove
                  ? g.legalMoves().toSet()
                  : const <int>{};
              Widget pit(int i) => _Pit(
                count: g.pits[i],
                size: cell,
                last: g.last == i,
                playable: legal.contains(i),
                label:
                    '${Mancala.ownsPit(0, i) ? session.sideName(0) : session.sideName(1)} '
                    'pit ${Mancala.ownsPit(0, i) ? i + 1 : i - 6}, '
                    '${g.pits[i]} seed${g.pits[i] == 1 ? '' : 's'}',
                onTap: () => session.tapPit(i),
              );
              Widget store(int side) => _Store(
                count: g.store(side),
                width: cell,
                height: h - 16,
                colour: side == 0 ? AppColors.emerald : AppColors.gold,
                last: g.last == Mancala.storeOf(side),
                label: '${session.sideName(side)} store, ${g.store(side)}',
              );
              return Container(
                width: w + 16,
                height: h + 16,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF6B4A2B), Color(0xFF4F3520)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(cell * 0.6),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x66000000),
                      blurRadius: 12,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    store(1),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          // North row runs right to left: pit 12 first.
                          Row(
                            children: [
                              for (var i = 12; i >= 7; i--)
                                Expanded(child: pit(i)),
                            ],
                          ),
                          Row(
                            children: [
                              for (var i = 0; i <= 5; i++)
                                Expanded(child: pit(i)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    store(0),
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

/// Seeds drawn as small pebbles; large counts show a number instead.
class _Seeds extends StatelessWidget {
  const _Seeds({super.key, required this.count, required this.size});
  final int count;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (count == 0) return const SizedBox.shrink();
    if (count > 9) {
      return Text(
        '$count',
        style: TextStyle(
          fontSize: size * 0.34,
          fontWeight: FontWeight.w800,
          color: AppColors.light,
        ),
      );
    }
    final r = size * 0.085;
    final box = size * 0.7;
    final c = box / 2;
    // One seed in the middle, the rest on a ring around it.
    final offsets = <Offset>[];
    if (count == 1) {
      offsets.add(Offset.zero);
    } else if (count <= 6) {
      for (var k = 0; k < count; k++) {
        final a = -math.pi / 2 + k * 2 * math.pi / count;
        offsets.add(Offset(math.cos(a), math.sin(a)) * (r * 1.5));
      }
    } else {
      offsets.add(Offset.zero);
      for (var k = 0; k < count - 1; k++) {
        final a = -math.pi / 2 + k * 2 * math.pi / (count - 1);
        offsets.add(Offset(math.cos(a), math.sin(a)) * (r * 2.15));
      }
    }
    return SizedBox.square(
      dimension: box,
      child: Stack(
        children: [
          for (var k = 0; k < count; k++)
            Positioned(
              left: c + offsets[k].dx - r,
              top: c + offsets[k].dy - r,
              child: Container(
                width: r * 2,
                height: r * 2,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const [
                    Color(0xFFE6B85C),
                    Color(0xFF43B581),
                    Color(0xFFF2EBDD),
                    Color(0xFFD9825B),
                  ][k % 4],
                  boxShadow: const [
                    BoxShadow(color: Color(0x66000000), blurRadius: 2),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Pit extends StatelessWidget {
  const _Pit({
    required this.count,
    required this.size,
    required this.last,
    required this.playable,
    required this.label,
    required this.onTap,
  });
  final int count;
  final double size;
  final bool last;
  final bool playable;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: playable,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: AspectRatio(
          aspectRatio: 1,
          child: Padding(
            padding: EdgeInsets.all(size * 0.06),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF2E1F12),
                border: Border.all(
                  color: last
                      ? AppColors.light
                      : playable
                      ? AppColors.emerald
                      : Colors.transparent,
                  width: 2.5,
                ),
              ),
              alignment: Alignment.center,
              child: ExcludeSemantics(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      child: _Seeds(
                        key: ValueKey(count),
                        count: count,
                        size: size,
                      ),
                    ),
                    if (count > 0 && count <= 9)
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Text(
                          '$count',
                          style: TextStyle(
                            fontSize: math.max(size * 0.2, 11),
                            fontWeight: FontWeight.w800,
                            color: AppColors.light.withValues(alpha: 0.85),
                          ),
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

class _Store extends StatelessWidget {
  const _Store({
    required this.count,
    required this.width,
    required this.height,
    required this.colour,
    required this.last,
    required this.label,
  });
  final int count;
  final double width;
  final double height;
  final Color colour;
  final bool last;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      child: Container(
        width: width * 0.9,
        height: height,
        margin: EdgeInsets.symmetric(horizontal: width * 0.05),
        decoration: BoxDecoration(
          color: const Color(0xFF2E1F12),
          borderRadius: BorderRadius.circular(width * 0.45),
          border: Border.all(
            color: last ? AppColors.light : colour.withValues(alpha: 0.6),
            width: 2.5,
          ),
        ),
        alignment: Alignment.center,
        child: ExcludeSemantics(
          child: FittedBox(
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: width * 0.42,
                  fontWeight: FontWeight.w800,
                  color: colour,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
