import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';
import '../../../core/game_module.dart';
import 'logic/game_2048_engine.dart';

class Game2048Module extends GameModule {
  const Game2048Module();

  static const sizes = [4, 5, 3];

  @override
  GameMeta get meta => const GameMeta(
    id: 'game_2048',
    name: '2048',
    tagline: 'Slide, merge, reach 2048',
    description:
        'Swipe to slide every tile at once. Two tiles with the same number '
        'merge into one. A new tile appears after each move. Reach the '
        '2048 tile, then keep going for a higher score.',
    category: GameCategory.puzzle,
    icon: Icons.grid_4x4_rounded,
    accent: Color(0xFFB98A3E),
    difficulties: [Difficulty.medium],
    scoreLabel: 'Best score',
    variants: ['4 × 4', '5 × 5', '3 × 3'],
    variantLabel: 'Board',
    instructions: [
      'Swipe up, down, left or right (arrow keys work too).',
      'Equal tiles that touch merge and add to your score.',
      'Each tile merges only once per move.',
      'Undo takes back your last move.',
      'The game ends when no move is possible.',
    ],
  );

  @override
  GameSession createSession(GameLaunch launch) => Game2048Session(launch);
}

class Game2048Session extends GameSession {
  Game2048Session(super.launch, {int? seed}) : _seed = seed {
    final size = Game2048Module.sizes[launch.variant.clamp(0, 2)];
    final cur = launch.savedState?['current'];
    if (cur is Map && cur['setup'] == launch.setupKey) {
      engine = Game2048Engine.fromJson(
        (cur['state'] as Map).cast<String, Object?>(),
        seed: seed,
      );
      if (engine != null && !engine!.hasMoves) engine = null;
    }
    engine ??= _fresh(size);
    _hud = ValueNotifier(_hudState());
    _actions = [
      GameAction(
        id: 'undo',
        label: 'Undo',
        icon: Icons.undo_rounded,
        onPressed: undo,
        enabled: false,
      ),
    ];
  }

  final int? _seed;
  Game2048Engine? engine;
  Game2048Engine get e => engine!;
  late final ValueNotifier<HudState> _hud;
  late final List<GameAction> _actions;
  final ValueNotifier<int> revision = ValueNotifier(0);
  bool _over = false;

  Game2048Engine _fresh(int size) => Game2048Engine(
    size: size,
    seed: _seed,
    // Smaller boards aim lower so they are winnable.
    target: size == 3 ? 256 : 2048,
  );

  HudState _hudState() => HudState(
    title: 'Score ${e.score}',
    detail: '${e.moves} moves  ·  best tile ${e.maxTile}',
  );

  void _refresh() {
    _hud.value = _hudState();
    _actions[0].enabled.value = e.canUndo && !_over;
    revision.value++;
  }

  void _haptic(Future<void> Function() f) {
    launch.feel(f);
  }

  bool slide(SlideDir d) {
    if (isPaused || _over) return false;
    final before = e.score;
    final hadTarget = e.reachedTarget;
    if (!e.slide(d)) return false;
    _haptic(
      e.score > before
          ? HapticFeedback.lightImpact
          : HapticFeedback.selectionClick,
    );
    _refresh();
    if (e.reachedTarget && !hadTarget) {
      _haptic(HapticFeedback.heavyImpact);
      emit(ScoreUpdated(e.score));
      emit(SaveRequested(_save()));
      emit(
        GameCompleted(
          won: true,
          score: e.score,
          title: 'You made ${e.target}!',
          message: 'Score ${e.score} in ${e.moves} moves',
          canContinue: true,
          continueLabel: 'Keep playing',
        ),
      );
      return true;
    }
    if (!e.hasMoves) {
      _over = true;
      _refresh();
      _haptic(HapticFeedback.heavyImpact);
      emit(ScoreUpdated(e.score));
      emit(SaveRequested(_save()));
      emit(
        GameCompleted(
          won: e.reachedTarget,
          score: e.score,
          title: 'No moves left',
          message: 'Score ${e.score}  ·  best tile ${e.maxTile}',
        ),
      );
      return true;
    }
    emit(SaveRequested(_save()));
    return true;
  }

  void undo() {
    if (isPaused || _over || !e.undo()) return;
    _haptic(HapticFeedback.selectionClick);
    _refresh();
    emit(SaveRequested(_save()));
  }

  /// "Keep playing" after reaching the target.
  @override
  void nextRound() {}

  @override
  void restart() {
    engine = _fresh(e.size);
    _over = false;
    _refresh();
    emit(SaveRequested(_save()));
  }

  Map<String, dynamic> _save() => {
    if (!_over)
      'current': {
        'difficulty': launch.difficulty.name,
        'setup': launch.setupKey,
        'state': e.toJson(),
      },
  };

  @override
  Map<String, dynamic>? saveState() => _save();

  @override
  ValueListenable<HudState> get hud => _hud;

  @override
  List<GameAction> get actions => _actions;

  @override
  Widget buildView(BuildContext context) => _Board2048(session: this);

  @override
  void dispose() {
    _hud.dispose();
    revision.dispose();
    super.dispose();
  }
}

/// Tile colours on the Playvault palette: cream → gold → coral → emerald.
(Color, Color) tileColors(int v) => switch (v) {
  2 => (const Color(0xFFF2EBDD), const Color(0xFF2B2A24)),
  4 => (const Color(0xFFE8DCBF), const Color(0xFF2B2A24)),
  8 => (const Color(0xFFE6B85C), const Color(0xFF1B1608)),
  16 => (const Color(0xFFE29A48), Colors.white),
  32 => (const Color(0xFFDD7A4A), Colors.white),
  64 => (const Color(0xFFD95D52), Colors.white),
  128 => (const Color(0xFF8ACFA6), const Color(0xFF10261B)),
  256 => (const Color(0xFF66C190), const Color(0xFF0D2016)),
  512 => (const Color(0xFF43B581), Colors.white),
  1024 => (const Color(0xFF2F9A6B), Colors.white),
  2048 => (const Color(0xFF1F7A55), const Color(0xFFFFE3A3)),
  _ => (const Color(0xFF0F3D2C), const Color(0xFFE6B85C)),
};

class _Board2048 extends StatefulWidget {
  const _Board2048({required this.session});
  final Game2048Session session;
  @override
  State<_Board2048> createState() => _Board2048State();
}

class _Board2048State extends State<_Board2048> {
  final FocusNode _focus = FocusNode();
  Offset _drag = Offset.zero;
  bool _fired = false;

  Game2048Session get s => widget.session;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent ev) {
    if (ev is! KeyDownEvent) return KeyEventResult.ignored;
    final d = switch (ev.logicalKey) {
      LogicalKeyboardKey.arrowUp => SlideDir.up,
      LogicalKeyboardKey.arrowDown => SlideDir.down,
      LogicalKeyboardKey.arrowLeft => SlideDir.left,
      LogicalKeyboardKey.arrowRight => SlideDir.right,
      _ => null,
    };
    if (d == null) return KeyEventResult.ignored;
    s.slide(d);
    return KeyEventResult.handled;
  }

  void _update(DragUpdateDetails d) {
    if (_fired) return;
    _drag += d.delta;
    if (_drag.distance < 24) return;
    _fired = true;
    final horizontal = _drag.dx.abs() > _drag.dy.abs();
    s.slide(
      horizontal
          ? (_drag.dx > 0 ? SlideDir.right : SlideDir.left)
          : (_drag.dy > 0 ? SlideDir.down : SlideDir.up),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (_) {
          _drag = Offset.zero;
          _fired = false;
        },
        onPanUpdate: _update,
        child: LayoutBuilder(
          builder: (context, c) {
            final side = math.min(c.maxWidth, c.maxHeight) - 24;
            return Center(
              child: SizedBox.square(
                dimension: side,
                child: ValueListenableBuilder<int>(
                  valueListenable: s.revision,
                  builder: (context, _, _) => _grid(side),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _grid(double side) {
    final e = s.e;
    final n = e.size;
    final gap = side * (n >= 5 ? 0.022 : 0.028);
    final cell = (side - gap * (n + 1)) / n;
    Offset pos(int r, int c) =>
        Offset(gap + c * (cell + gap), gap + r * (cell + gap));
    const slide = Duration(milliseconds: 110);
    return Semantics(
      label: '2048 board, score ${e.score}',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(Radii.md),
        ),
        child: Stack(
          children: [
            for (var r = 0; r < n; r++)
              for (var c = 0; c < n; c++)
                Positioned(
                  left: pos(r, c).dx,
                  top: pos(r, c).dy,
                  width: cell,
                  height: cell,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(cell * 0.12),
                    ),
                  ),
                ),
            // Tiles that merged away slide under their partner.
            for (final t in e.lastMerged)
              AnimatedPositioned(
                key: ValueKey(t.id),
                duration: slide,
                curve: Curves.easeOut,
                left: pos(t.row, t.col).dx,
                top: pos(t.row, t.col).dy,
                width: cell,
                height: cell,
                child: _TileView(value: t.value, cell: cell),
              ),
            for (final t in e.tiles)
              AnimatedPositioned(
                key: ValueKey(t.id),
                duration: slide,
                curve: Curves.easeOut,
                left: pos(t.row, t.col).dx,
                top: pos(t.row, t.col).dy,
                width: cell,
                height: cell,
                child: _TileView(
                  // Changing the key restarts the pop when a tile merges.
                  key: ValueKey('${t.id}:${t.value}:${t.isNew}'),
                  value: t.value,
                  cell: cell,
                  appear: t.isNew,
                  pop: t.merged,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TileView extends StatelessWidget {
  const _TileView({
    super.key,
    required this.value,
    required this.cell,
    this.appear = false,
    this.pop = false,
  });
  final int value;
  final double cell;
  final bool appear;
  final bool pop;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = tileColors(value);
    final digits = '$value'.length;
    final tile = DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(cell * 0.12),
      ),
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(cell * 0.08),
          child: FittedBox(
            child: Text(
              '$value',
              style: TextStyle(
                color: fg,
                fontWeight: FontWeight.w800,
                fontSize: cell * (digits <= 2 ? 0.46 : 0.36),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ),
    );
    if (!appear && !pop) return tile;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: appear ? 0.0 : 1.0, end: 1.0),
      duration: Duration(milliseconds: appear ? 180 : 160),
      // Spawned tiles wait for the slide; merges pop on arrival.
      curve: appear
          ? const Interval(0.45, 1, curve: Curves.easeOutBack)
          : Curves.easeOut,
      builder: (context, v, child) {
        final scale = pop ? 1 + 0.14 * math.sin(v * math.pi) : v;
        return Transform.scale(scale: scale, child: child);
      },
      child: tile,
    );
  }
}
