import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';
import '../../../core/game_module.dart';
import 'logic/memory_engine.dart';

class MemoryMatchModule extends GameModule {
  const MemoryMatchModule();

  /// rows × cols in portrait (landscape shows it turned).
  static (int, int) gridFor(Difficulty d) => switch (d) {
    Difficulty.easy => (4, 3),
    Difficulty.medium => (4, 4),
    Difficulty.hard => (6, 4),
  };

  @override
  GameMeta get meta => const GameMeta(
    id: 'memory_match',
    name: 'Memory Match',
    tagline: 'Flip two, find the pairs',
    description:
        'All cards start face down. Turn over two at a time and remember '
        'what you saw. Matching pairs stay up. Clear the table in as few '
        'moves as you can.',
    category: GameCategory.brain,
    icon: Icons.flip_to_front_rounded,
    accent: Color(0xFF8A6BB8),
    showTimer: true,
    scoreLabel: 'Fewest moves',
    higherScoreIsBetter: false,
    instructions: [
      'Tap a card to turn it over, then tap a second one.',
      'A matching pair stays face up.',
      'A wrong pair turns back over after a moment.',
      'Each pair of cards turned counts as one move.',
    ],
  );

  @override
  GameSession createSession(GameLaunch launch) => MemoryMatchSession(launch);
}

/// Card faces: icon and colour (no emoji, all from the bundled icon font).
const _faces = <(IconData, Color, String)>[
  (Icons.star_rounded, Color(0xFFE6B85C), 'Star'),
  (Icons.favorite_rounded, Color(0xFFD95D52), 'Heart'),
  (Icons.eco_rounded, Color(0xFF43B581), 'Leaf'),
  (Icons.water_drop_rounded, Color(0xFF5B9BD5), 'Drop'),
  (Icons.bolt_rounded, Color(0xFFF2C14E), 'Bolt'),
  (Icons.music_note_rounded, Color(0xFFB48EDB), 'Note'),
  (Icons.local_florist_rounded, Color(0xFFEB7FA6), 'Flower'),
  (Icons.pets_rounded, Color(0xFFC98A5E), 'Paw'),
  (Icons.ac_unit_rounded, Color(0xFF7FD3E6), 'Snowflake'),
  (Icons.wb_sunny_rounded, Color(0xFFF29E4C), 'Sun'),
  (Icons.nightlight_round, Color(0xFFA9B7AD), 'Moon'),
  (Icons.anchor_rounded, Color(0xFF4F7A8C), 'Anchor'),
];

class MemoryMatchSession extends GameSession {
  MemoryMatchSession(super.launch, {this.seed}) {
    final cur = launch.savedState?['current'];
    if (cur is Map && cur['difficulty'] == launch.difficulty.name) {
      engine = MemoryEngine.fromJson((cur['state'] as Map).cast());
      if (engine?.isComplete ?? false) engine = null;
    }
    engine ??= _fresh();
    _hud = ValueNotifier(_hudState());
  }

  final int? seed;
  MemoryEngine? engine;
  MemoryEngine get e => engine!;
  late final ValueNotifier<HudState> _hud;
  final ValueNotifier<int> revision = ValueNotifier(0);
  Timer? _hide;
  bool _done = false;

  /// How long a wrong pair stays visible.
  static const reveal = Duration(milliseconds: 850);

  MemoryEngine _fresh() {
    final (r, c) = MemoryMatchModule.gridFor(launch.difficulty);
    return MemoryEngine(pairs: r * c ~/ 2, seed: seed);
  }

  HudState _hudState() => HudState(
    title: '${e.matchedPairs} / ${e.pairs} pairs',
    detail: '${e.moves} moves',
  );

  void _refresh() {
    _hud.value = _hudState();
    revision.value++;
  }

  void _haptic(Future<void> Function() f) {
    launch.feel(f);
  }

  void tapCard(int i) {
    if (isPaused || _done) return;
    final hadWaiting = e.waiting;
    final r = e.flip(i);
    if (r == FlipResult.ignored) return;
    if (hadWaiting) _hide?.cancel();
    switch (r) {
      case FlipResult.first:
        _haptic(HapticFeedback.selectionClick);
      case FlipResult.match:
        _haptic(HapticFeedback.mediumImpact);
      case FlipResult.mismatch:
        _haptic(HapticFeedback.lightImpact);
        _hide = Timer(reveal, () {
          e.hideMismatch();
          _refresh();
        });
      case FlipResult.ignored:
        break;
    }
    _refresh();
    if (e.isComplete) {
      _done = true;
      _haptic(HapticFeedback.heavyImpact);
      emit(ScoreUpdated(e.moves));
      emit(SaveRequested(_save()));
      final s = e.stars;
      emit(
        GameCompleted(
          won: true,
          score: e.moves,
          title: 'All pairs found!',
          message:
              '${'★' * s}${'☆' * (3 - s)}  ·  ${e.moves} moves  ·  '
              'best streak ${e.bestStreak}',
        ),
      );
    } else if (r != FlipResult.first) {
      emit(SaveRequested(_save()));
    }
  }

  @override
  void restart() {
    _hide?.cancel();
    engine = _fresh();
    _done = false;
    _refresh();
    emit(SaveRequested(_save()));
  }

  Map<String, dynamic> _save() => {
    if (!_done && e.moves > 0)
      'current': {'difficulty': launch.difficulty.name, 'state': e.toJson()},
  };

  @override
  Map<String, dynamic>? saveState() => _save();

  @override
  ValueListenable<HudState> get hud => _hud;

  @override
  List<GameAction> get actions => const [];

  @override
  Widget buildView(BuildContext context) => _Table(session: this);

  @override
  void dispose() {
    _hide?.cancel();
    _hud.dispose();
    revision.dispose();
    super.dispose();
  }
}

class _Table extends StatelessWidget {
  const _Table({required this.session});
  final MemoryMatchSession session;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final (pr, pc) = MemoryMatchModule.gridFor(session.launch.difficulty);
        final wide = c.maxWidth > c.maxHeight;
        final rows = wide ? pc : pr;
        final cols = wide ? pr : pc;
        const gap = 10.0, pad = 16.0;
        const ratio = 0.78; // card width / height
        var w = (c.maxWidth - pad * 2 - gap * (cols - 1)) / cols;
        var h = w / ratio;
        final maxH = (c.maxHeight - pad * 2 - gap * (rows - 1)) / rows;
        if (h > maxH) {
          h = maxH;
          w = h * ratio;
        }
        return Center(
          child: ValueListenableBuilder<int>(
            valueListenable: session.revision,
            builder: (context, _, _) => SizedBox(
              width: cols * w + (cols - 1) * gap,
              height: rows * h + (rows - 1) * gap,
              child: Stack(
                children: [
                  for (var i = 0; i < session.e.faces.length; i++)
                    Positioned(
                      left: (i % cols) * (w + gap),
                      top: (i ~/ cols) * (h + gap),
                      width: w,
                      height: h,
                      child: _Card(
                        index: i,
                        face: _faces[session.e.faces[i] % _faces.length],
                        up: session.e.isFaceUp(i),
                        matched: session.e.matched[i],
                        onTap: () => session.tapCard(i),
                      ),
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

class _Card extends StatelessWidget {
  const _Card({
    required this.index,
    required this.face,
    required this.up,
    required this.matched,
    required this.onTap,
  });
  final int index;
  final (IconData, Color, String) face;
  final bool up;
  final bool matched;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: up
          ? 'Card ${index + 1}, ${face.$3}'
          : 'Card ${index + 1}, face down',
      child: GestureDetector(
        onTap: onTap,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: up ? 1 : 0),
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeInOutCubic,
          builder: (context, t, _) {
            final showFace = t >= 0.5;
            final angle = t * math.pi;
            return Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0012)
                ..rotateY(angle),
              child: showFace
                  // Undo the mirror so the face reads correctly.
                  ? Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.rotationY(math.pi),
                      child: _front(),
                    )
                  : _back(),
            );
          },
        ),
      ),
    );
  }

  Widget _front() => LayoutBuilder(
    builder: (context, c) => AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      decoration: BoxDecoration(
        color: AppColors.light,
        borderRadius: BorderRadius.circular(Radii.sm),
        border: Border.all(
          color: matched ? AppColors.emerald : Colors.transparent,
          width: 3,
        ),
      ),
      child: Center(
        child: Icon(
          face.$1,
          color: face.$2,
          size: math.min(c.maxWidth, c.maxHeight) * 0.55,
        ),
      ),
    ),
  );

  Widget _back() => LayoutBuilder(
    builder: (context, c) => DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.sm),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2F7F5C), Color(0xFF1C4D3A)],
        ),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.5)),
      ),
      child: Center(
        child: Icon(
          Icons.question_mark_rounded,
          color: AppColors.gold.withValues(alpha: 0.75),
          size: math.min(c.maxWidth, c.maxHeight) * 0.4,
        ),
      ),
    ),
  );
}
