import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';
import '../../../core/game_module.dart';
import 'logic/sliding_engine.dart';

class SlidingTilesModule extends GameModule {
  const SlidingTilesModule();

  static int sizeFor(Difficulty d) => switch (d) {
    Difficulty.easy => 3,
    Difficulty.medium => 4,
    Difficulty.hard => 5,
  };

  @override
  GameMeta get meta => const GameMeta(
    id: 'sliding_tiles',
    name: 'Sliding Tiles',
    tagline: 'Slide the numbers into order',
    description:
        'The numbered tiles are jumbled around one empty space. Slide them '
        'back into order, 1 in the top-left corner and the gap at the end. '
        'Fewer moves is better.',
    category: GameCategory.puzzle,
    icon: Icons.apps_rounded,
    accent: Color(0xFF5C8F7A),
    showTimer: true,
    scoreLabel: 'Fewest moves',
    higherScoreIsBetter: false,
    instructions: [
      'Tap a tile in the same row or column as the gap to slide it.',
      'Tiles between them slide together.',
      'You can also swipe, or use the arrow keys.',
      'Tiles in their right place turn green.',
    ],
  );

  @override
  GameSession createSession(GameLaunch launch) => SlidingTilesSession(launch);
}

class SlidingTilesSession extends GameSession {
  SlidingTilesSession(super.launch, {this.seed}) {
    final cur = launch.savedState?['current'];
    if (cur is Map && cur['difficulty'] == launch.difficulty.name) {
      puzzle = SlidingPuzzle.fromJson((cur['state'] as Map).cast());
      if (puzzle?.isSolved ?? false) puzzle = null;
      if (puzzle != null) _before = (cur['seconds'] as int?) ?? 0;
    }
    puzzle ??= _fresh();
    _hud = ValueNotifier(_hudState());
    _clock.start();
  }

  final int? seed;
  SlidingPuzzle? puzzle;
  SlidingPuzzle get p => puzzle!;
  late final ValueNotifier<HudState> _hud;
  final ValueNotifier<int> revision = ValueNotifier(0);
  bool _done = false;
  int _before = 0;
  final Stopwatch _clock = Stopwatch();
  int get seconds => _before + _clock.elapsed.inSeconds;

  @override
  int? get elapsedSeconds => seconds;

  SlidingPuzzle _fresh() => SlidingPuzzle.shuffled(
    SlidingTilesModule.sizeFor(launch.difficulty),
    seed: seed,
  );

  HudState _hudState() {
    final ok = [for (var i = 0; i < p.tiles.length; i++) p.inPlace(i)]
        .where((x) => x)
        .length;
    return HudState(
      title: '${p.moves} moves',
      detail: '$ok / ${p.tiles.length - 1} in place',
    );
  }

  void _haptic(Future<void> Function() f) {
    launch.feel(f);
  }

  void tapCell(int cell) {
    if (isPaused || _done) return;
    if (p.tap(cell).isEmpty) return;
    _afterMove();
  }

  void swipe(int dr, int dc) {
    if (isPaused || _done) return;
    if (p.slide(dr, dc)) _afterMove();
  }

  void _afterMove() {
    _haptic(HapticFeedback.selectionClick);
    _hud.value = _hudState();
    revision.value++;
    if (p.isSolved) {
      _done = true;
      _clock.stop();
      _haptic(HapticFeedback.heavyImpact);
      emit(ScoreUpdated(p.moves));
      emit(SaveRequested(_save()));
      final m = seconds ~/ 60, s = seconds % 60;
      emit(
        GameCompleted(
          won: true,
          score: p.moves,
          title: 'In order!',
          message: '${p.moves} moves  ·  $m:${s.toString().padLeft(2, '0')}',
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
    if (!_done && p.moves > 0)
      'current': {
        'difficulty': launch.difficulty.name,
        'state': p.toJson(),
        'seconds': seconds,
      },
  };

  @override
  Map<String, dynamic>? saveState() => _save();

  @override
  ValueListenable<HudState> get hud => _hud;

  @override
  List<GameAction> get actions => const [];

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
  final SlidingTilesSession session;

  @override
  State<_Board> createState() => _BoardState();
}

class _BoardState extends State<_Board> {
  final FocusNode _focus = FocusNode();
  Offset _drag = Offset.zero;
  bool _fired = false;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent ev) {
    if (ev is! KeyDownEvent) return KeyEventResult.ignored;
    final d = switch (ev.logicalKey) {
      LogicalKeyboardKey.arrowUp => (-1, 0),
      LogicalKeyboardKey.arrowDown => (1, 0),
      LogicalKeyboardKey.arrowLeft => (0, -1),
      LogicalKeyboardKey.arrowRight => (0, 1),
      _ => null,
    };
    if (d == null) return KeyEventResult.ignored;
    widget.session.swipe(d.$1, d.$2);
    return KeyEventResult.handled;
  }

  void _update(DragUpdateDetails d) {
    if (_fired) return;
    _drag += d.delta;
    if (_drag.distance < 24) return;
    _fired = true;
    if (_drag.dx.abs() > _drag.dy.abs()) {
      widget.session.swipe(0, _drag.dx > 0 ? 1 : -1);
    } else {
      widget.session.swipe(_drag.dy > 0 ? 1 : -1, 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: GestureDetector(
        onPanStart: (_) {
          _drag = Offset.zero;
          _fired = false;
        },
        onPanUpdate: _update,
        child: LayoutBuilder(
          builder: (context, c) {
            final side = math.min(c.maxWidth, c.maxHeight) - 32;
            return Center(
              child: ValueListenableBuilder<int>(
                valueListenable: s.revision,
                builder: (context, _, _) {
                  final p = s.p;
                  const gap = 6.0;
                  final cell = (side - gap * (p.n + 1)) / p.n;
                  return Container(
                    width: side,
                    height: side,
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(Radii.md),
                      border: Border.all(color: AppColors.cardHigh),
                    ),
                    child: Stack(
                      children: [
                        for (var i = 0; i < p.tiles.length; i++)
                          if (p.tiles[i] != 0)
                            AnimatedPositioned(
                              // Keyed by number so a tile glides to its
                              // new cell.
                              key: ValueKey(p.tiles[i]),
                              duration: const Duration(milliseconds: 120),
                              curve: Curves.easeOutCubic,
                              left: gap + (i % p.n) * (cell + gap) - 1,
                              top: gap + (i ~/ p.n) * (cell + gap) - 1,
                              width: cell,
                              height: cell,
                              child: _Tile(
                                number: p.tiles[i],
                                inPlace: p.inPlace(i),
                                size: cell,
                                onTap: () => s.tapCell(i),
                              ),
                            ),
                      ],
                    ),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.number,
    required this.inPlace,
    required this.size,
    required this.onTap,
  });
  final int number;
  final bool inPlace;
  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Tile $number${inPlace ? ', in place' : ''}',
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            color: inPlace ? const Color(0xFF2E6B4F) : AppColors.light,
            borderRadius: BorderRadius.circular(Radii.sm),
            boxShadow: const [
              BoxShadow(
                color: Color(0x55000000),
                blurRadius: 4,
                offset: Offset(0, 2),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: ExcludeSemantics(
            child: Text(
              '$number',
              style: TextStyle(
                fontSize: size * 0.4,
                fontWeight: FontWeight.w800,
                color: inPlace ? AppColors.text : const Color(0xFF22302A),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
