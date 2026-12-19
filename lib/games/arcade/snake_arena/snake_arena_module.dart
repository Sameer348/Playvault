import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../../app/theme.dart';
import '../../../core/game_module.dart';
import 'src/data/skins.dart';
import 'src/game/engine/game_controller.dart' as arena;
import 'src/game/rendering/arena_renderer.dart';
import 'src/game/rendering/game_assets.dart';
import 'src/game/rendering/game_painter.dart';
import 'src/game/rendering/sprite_atlas.dart';
import 'src/models/arena_theme.dart';
import 'src/models/game_mode.dart' as arena;
import 'src/models/game_settings.dart';
import 'src/services/audio/audio_service.dart';
import 'src/services/audio/haptics_service.dart';
import 'src/widgets/joystick/joystick.dart';

/// Snake Arena, ported from the standalone snake_arena app: steer with the
/// joystick, eat to grow, make rivals crash into you.
class SnakeArenaModule extends GameModule {
  const SnakeArenaModule();

  static const modes = [
    arena.GameMode.classic,
    arena.GameMode.timeChallenge,
    arena.GameMode.survival,
    arena.GameMode.endless,
    arena.GameMode.practice,
  ];

  @override
  GameMeta get meta => GameMeta(
    id: 'snake_arena',
    name: 'Snake Arena',
    tagline: 'Grow big and outsmart rival snakes',
    description:
        'Glide around the arena eating glowing food to grow longer. Rival '
        'snakes that touch your body crash and turn into food. Boost for a '
        'burst of speed at the cost of length. Five modes, all offline, '
        'against computer snakes.',
    category: GameCategory.arcade,
    icon: Icons.all_inclusive_rounded,
    accent: const Color(0xFF3E9A6E),
    orientation: GameOrientation.both,
    scoreLabel: 'Best score',
    variants: const ['Classic', 'Timed', 'Survival', 'Endless', 'Practice'],
    variantLabel: 'Mode',
    instructions: const [
      'Drag anywhere on the left part of the screen to steer.',
      'Hold the bolt button to boost. Boosting costs length.',
      'Your head must not touch another snake or the wall.',
      'Rivals that hit your body crash and leave food behind.',
      'Practice mode has soft walls and instant respawns.',
    ],
  );

  @override
  GameSession createSession(GameLaunch launch) => SnakeArenaSession(launch);
}

/// The Playvault arena: emerald and gold on deep green, matching the hub.
const playvaultArena = ArenaTheme(
  id: 'playvault',
  name: 'Playvault Arena',
  bgInner: Color(0xFF1C2923),
  bgOuter: Color(0xFF0B1210),
  grid: Color(0x1A43B581),
  border: Color(0xFF43B581),
  gridStyle: GridStyle.dots,
  foodColors: [
    Color(0xFF43B581),
    Color(0xFFE6B85C),
    Color(0xFFF2EBDD),
    Color(0xFFD95D52),
    Color(0xFF8FD3B0),
  ],
  decor: ArenaDecor.fireflies,
  decorColor: Color(0xFFE6B85C),
);

class SnakeArenaSession extends GameSession {
  SnakeArenaSession(super.launch) {
    _hud = ValueNotifier(const HudState(title: 'Length 0'));
    _build();
  }

  late final ValueNotifier<HudState> _hud;
  final ValueNotifier<arena.GameController?> controller = ValueNotifier(null);
  late final AudioService _audio = AudioService(
    soundEnabled: launch.soundEnabled,
  );
  late final HapticsService _haptics = HapticsService(
    enabled: launch.hapticsEnabled,
  );
  bool _over = false;
  int? seed;

  arena.GameMode get mode =>
      SnakeArenaModule.modes[launch.variant.clamp(
        0,
        SnakeArenaModule.modes.length - 1,
      )];

  arena.Difficulty get _difficulty => mode == arena.GameMode.practice
      ? arena.Difficulty.easy
      : switch (launch.difficulty) {
          Difficulty.easy => arena.Difficulty.easy,
          Difficulty.medium => arena.Difficulty.normal,
          Difficulty.hard => arena.Difficulty.hard,
        };

  void _build() {
    final old = controller.value;
    old?.hud.removeListener(_syncHud);
    final c = arena.GameController(
      mode: mode,
      difficulty: _difficulty,
      settings: GameSettings(vibration: launch.hapticsEnabled),
      skin: kSkins.firstWhere((s) => s.id == 'emerald'),
      arena: playvaultArena,
      audio: _audio,
      haptics: _haptics,
      seed: seed,
    )..onGameOver = _gameOver;
    c.hud.addListener(_syncHud);
    _over = false;
    controller.value = c;
    if (isPaused) c.setPaused(true);
    _syncHud();
    if (old != null) _disposeAfterFrame(old);
  }

  /// The view still paints and ticks [c] until it rebuilds, so it is only
  /// disposed once the next frame has been drawn.
  static void _disposeAfterFrame(arena.GameController c) {
    c.setPaused(true);
    SchedulerBinding.instance
      ..addPostFrameCallback((_) => c.dispose())
      ..scheduleFrame();
  }

  void _syncHud() {
    final c = controller.value;
    if (c == null) return;
    final h = c.hud.value;
    final time = h.timeLeft != null
        ? '${_clock(h.timeLeft!)} left'
        : _clock(h.elapsed);
    _hud.value = HudState(
      title: h.respawnIn > 0 ? 'Respawning…' : 'Length ${h.length}',
      score: h.score,
      detail: 'Rank ${h.rank}/${h.total}  ·  $time',
    );
  }

  static String _clock(double s) {
    final t = s.ceil().clamp(0, 99999);
    return '${t ~/ 60}:${(t % 60).toString().padLeft(2, '0')}';
  }

  void _gameOver() {
    if (_over) return;
    _over = true;
    final r = controller.value!.buildResult();
    emit(ScoreUpdated(r.score));
    final timeUp = mode == arena.GameMode.timeChallenge;
    final survived = !r.died || timeUp;
    emit(
      GameCompleted(
        won: survived,
        score: r.score,
        title: timeUp ? "Time's up" : (r.died ? 'You crashed' : 'Round over'),
        message:
            'Score ${r.score}  ·  longest ${r.maxLength}  ·  '
            '${r.kills} ${r.kills == 1 ? 'rival' : 'rivals'} eliminated'
            '${r.killedBy != null ? '\nTaken out by ${r.killedBy}' : ''}',
      ),
    );
  }

  @override
  ValueListenable<HudState> get hud => _hud;

  @override
  List<GameAction> get actions => const [];

  @override
  void pause() {
    super.pause();
    controller.value?.setPaused(true);
  }

  @override
  void resume() {
    super.resume();
    controller.value?.setPaused(false);
  }

  @override
  void restart() => _build();

  /// A real-time round cannot be resumed after leaving, so nothing is saved.
  @override
  Map<String, dynamic>? saveState() => null;

  @override
  Widget buildView(BuildContext context) => _ArenaView(session: this);

  @override
  void dispose() {
    final c = controller.value;
    if (c != null) {
      c.hud.removeListener(_syncHud);
      c.onGameOver = null;
      _disposeAfterFrame(c);
    }
    _hud.dispose();
    super.dispose();
  }
}

class _ArenaView extends StatefulWidget {
  const _ArenaView({required this.session});
  final SnakeArenaSession session;
  @override
  State<_ArenaView> createState() => _ArenaViewState();
}

class _ArenaViewState extends State<_ArenaView>
    with SingleTickerProviderStateMixin {
  SpriteAtlas? _atlas;
  final _renderer = ArenaRenderer(playvaultArena);
  late final Ticker _ticker = createTicker(
    (e) => widget.session.controller.value?.tick(e),
  );

  @override
  void initState() {
    super.initState();
    GameAssets.atlas().then((a) {
      if (!mounted) return;
      setState(() => _atlas = a);
      _ticker.start();
    });
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final atlas = _atlas;
    if (atlas == null) {
      return Center(child: CircularProgressIndicator(color: AppColors.emerald));
    }
    return ValueListenableBuilder<arena.GameController?>(
      valueListenable: widget.session.controller,
      builder: (context, c, _) {
        if (c == null) return const SizedBox.shrink();
        return LayoutBuilder(
          builder: (context, box) {
            c.screen = box.biggest;
            final wide = box.maxWidth > box.maxHeight;
            final boost = (box.biggest.shortestSide * 0.2).clamp(64.0, 92.0);
            return ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RepaintBoundary(
                    child: CustomPaint(
                      painter: GamePainter(
                        world: c.world,
                        camera: c.camera,
                        atlas: atlas,
                        arena: _renderer,
                        quality: GraphicsQuality.high,
                        repaint: c.frame,
                      ),
                      size: box.biggest,
                    ),
                  ),
                  Positioned(
                    left: 0,
                    top: box.maxHeight * (wide ? 0.1 : 0.2),
                    bottom: 0,
                    width: box.maxWidth * (wide ? 0.5 : 0.66),
                    child: VirtualJoystick(
                      sensitivity: 0.6,
                      restAlignment: const Alignment(-0.35, 0.6),
                      onDirection: c.steer,
                    ),
                  ),
                  Positioned(
                    right: 20,
                    bottom: 20,
                    child: ValueListenableBuilder<arena.HudState>(
                      valueListenable: c.hud,
                      builder: (context, h, _) => BoostButton(
                        onChanged: c.setBoost,
                        enabled: h.boostAvailable,
                        size: boost,
                      ),
                    ),
                  ),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: IgnorePointer(
                      child: ValueListenableBuilder<arena.HudState>(
                        valueListenable: c.hud,
                        builder: (context, h, _) => _Leaders(rows: h.leaders),
                      ),
                    ),
                  ),
                  Align(
                    alignment: const Alignment(0, -0.55),
                    child: IgnorePointer(
                      child: ValueListenableBuilder<String?>(
                        valueListenable: c.banner,
                        builder: (context, text, _) => AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          child: text == null
                              ? const SizedBox.shrink()
                              : _Banner(key: ValueKey(text), text: text),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _Leaders extends StatelessWidget {
  const _Leaders({required this.rows});
  final List<arena.LeaderRow> rows;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final style = Theme.of(context).textTheme.labelSmall;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.background.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(Radii.sm),
        border: Border.all(color: AppColors.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < rows.length && i < 3; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 1.5),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: rows[i].color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 74,
                    child: Text(
                      '${i + 1}. ${rows[i].isPlayer ? 'You' : rows[i].name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style?.copyWith(
                        color: rows[i].isPlayer
                            ? AppColors.gold
                            : AppColors.text,
                        fontWeight: rows[i].isPlayer
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                  Text(
                    '${rows[i].length}',
                    style: style?.copyWith(color: AppColors.textMuted),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
    decoration: BoxDecoration(
      color: AppColors.surface.withValues(alpha: 0.9),
      borderRadius: BorderRadius.circular(Radii.pill),
      border: Border.all(color: AppColors.gold.withValues(alpha: 0.6)),
    ),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
        color: AppColors.gold,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.2,
      ),
    ),
  );
}
