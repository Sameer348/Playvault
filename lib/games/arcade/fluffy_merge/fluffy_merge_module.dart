import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';
import '../../../core/game_module.dart';
import 'src/core/constants/game_constants.dart';
import 'src/game/fluffy_game.dart';
import 'src/game/models/creature_spec.dart';
import 'src/game/models/power_up.dart';
import 'src/game/physics/physics_config.dart';

/// Fluffy Merge, ported from the standalone fluffy_merge app: drop plush
/// creatures into a jar; two of a kind merge into the next size up.
///
/// The original's shop, ads, analytics and purchases are not part of the
/// hub. Power-ups are earned only by playing.
class FluffyMergeModule extends GameModule {
  const FluffyMergeModule();

  @override
  GameMeta get meta => const GameMeta(
    id: 'fluffy_merge',
    name: 'Fluffy Merge',
    tagline: 'Drop, bounce and merge plush puffs',
    description:
        'Drop soft creatures into the jar. When two of the same kind touch, '
        'they merge into a bigger friend. Chain merges for combos and keep '
        'the pile below the line. Real physics: puffs roll, bounce and '
        'settle.',
    category: GameCategory.arcade,
    icon: Icons.bubble_chart_rounded,
    accent: Color(0xFFC98AA0),
    difficulties: [Difficulty.medium],
    scoreLabel: 'Best score',
    instructions: [
      'Drag inside the jar to aim, lift your finger to drop.',
      'Two puffs of the same kind merge into the next size.',
      'If the pile stays above the dashed line, the run ends.',
      'Reach new sizes to earn power-ups: Sweep, Pop, Grow and Shake.',
      'Pop and Grow: tap the button, then tap a puff.',
    ],
  );

  @override
  GameSession createSession(GameLaunch launch) => FluffyMergeSession(launch);
}

class FluffyMergeSession extends GameSession {
  FluffyMergeSession(super.launch) {
    final saved = launch.savedState;
    _best = (saved?['best'] as int?) ?? 0;
    final inv = saved?['powerUps'];
    for (final p in PowerUp.values) {
      // A new player starts with one of each so they can try them.
      _inventory[p] = inv is Map && inv[p.name] is int ? inv[p.name] as int : 1;
    }
    _hud = ValueNotifier(const HudState(title: 'Score 0'));
    _actions = [
      for (final p in PowerUp.values)
        GameAction(
          id: p.name,
          label: p.label,
          icon: _icon(p),
          onPressed: () => usePowerUp(p),
          enabled: _inventory[p]! > 0,
          badge: _inventory[p],
        ),
    ];
    _newGame();
  }

  static IconData _icon(PowerUp p) => switch (p) {
    PowerUp.sweep => Icons.cleaning_services_rounded,
    PowerUp.pop => Icons.radio_button_unchecked_rounded,
    PowerUp.grow => Icons.trending_up_rounded,
    PowerUp.shake => Icons.vibration_rounded,
  };

  final Map<PowerUp, int> _inventory = {};
  int _best = 0;
  int? seed;
  late final ValueNotifier<HudState> _hud;
  late final List<GameAction> _actions;
  final ValueNotifier<FluffyGame?> game = ValueNotifier(null);

  /// Power-up waiting for the player to tap a creature (Pop / Grow).
  PowerUp? picking;
  bool _over = false;

  FluffyGame get g => game.value!;
  int powerUpCount(PowerUp p) => _inventory[p]!;

  void _newGame() {
    final old = game.value;
    final ng = FluffyGame(seed: seed, bestScore: _best)
      ..addPowerUpEarnedListener(_earned)
      ..addGameOverListener(_gameOver)
      ..addScoredMergeListener((a) {
        _haptic(
          a.combo >= 3
              ? HapticFeedback.mediumImpact
              : HapticFeedback.lightImpact,
        );
      });
    ng.scoring.score.addListener(_syncHud);
    ng.nextLevel.addListener(_syncHud);
    _over = false;
    picking = null;
    for (final a in _actions) {
      a.active.value = false;
    }
    game.value = ng;
    if (isPaused) ng.paused = true;
    _syncHud();
    if (old != null) _disposeAfterFrame(old);
  }

  /// The view keeps the old game attached until it rebuilds, so its native
  /// physics world is only freed after the next frame.
  static void _disposeAfterFrame(FluffyGame old) {
    old.paused = true;
    SchedulerBinding.instance
      ..addPostFrameCallback((_) => old.disposeSession())
      ..scheduleFrame();
  }

  void _haptic(Future<void> Function() f) {
    launch.feel(f);
  }

  void _syncHud() {
    final gm = game.value;
    if (gm == null) return;
    final next = CreatureCatalog.byLevel(gm.nextLevel.value).name;
    _hud.value = HudState(
      title: 'Score ${gm.scoring.score.value}',
      detail: 'Next: $next',
    );
  }

  void _setCount(PowerUp p, int n) {
    _inventory[p] = n;
    final a = _actions.firstWhere((a) => a.id == p.name);
    a.badge.value = n;
    a.enabled.value = n > 0 || picking == p;
  }

  void _earned(PowerUp p) {
    _setCount(p, _inventory[p]! + 1);
    _haptic(HapticFeedback.mediumImpact);
    emit(SaveRequested(_save()));
  }

  void _consume(PowerUp p) {
    _setCount(p, _inventory[p]! - 1);
    _haptic(HapticFeedback.mediumImpact);
    emit(SaveRequested(_save()));
  }

  void usePowerUp(PowerUp p) {
    if (isPaused || _over || game.value?.isLoaded != true) return;
    if (picking == p) {
      _stopPicking(); // tapping the active tool again cancels it
      return;
    }
    _stopPicking();
    if (_inventory[p]! <= 0) return;
    switch (p) {
      case PowerUp.shake:
        g.powerUps.shake();
        _consume(p);
      case PowerUp.sweep:
        if (g.powerUps.sweepTargets().isEmpty) {
          emit(const GameNotice('The jar is empty, nothing to sweep.'));
          return;
        }
        g.powerUps.sweep();
        _consume(p);
      case PowerUp.pop:
      case PowerUp.grow:
        picking = p;
        _actions.firstWhere((a) => a.id == p.name).active.value = true;
        g.inputLocked = true;
        g.powerUps.highlight((c) => g.powerUps.canTarget(p, c));
        emit(GameNotice('Tap a puff to ${p == PowerUp.pop ? 'pop' : 'grow'}'));
    }
  }

  void _stopPicking() {
    final p = picking;
    picking = null;
    if (p != null) {
      _actions.firstWhere((a) => a.id == p.name).active.value = false;
      _setCount(p, _inventory[p]!);
    }
    final gm = game.value;
    if (gm != null && gm.isLoaded) {
      gm
        ..inputLocked = false
        ..powerUps.highlight(null);
    }
  }

  /// A tap in game pixels while a Pop / Grow target is being chosen.
  void pick(Offset px) {
    final p = picking;
    if (p == null) return;
    final c = g.powerUps.creatureAtPixel(Vector2(px.dx, px.dy), forPowerUp: p);
    if (c == null) return; // missed: stay in pick mode
    final ok = p == PowerUp.grow ? g.powerUps.grow(c) : g.powerUps.pop(c);
    _stopPicking();
    if (ok) _consume(p);
  }

  void aim(double px) {
    if (isPaused || picking != null || _over) return;
    game.value?.aimAtPixel(px);
  }

  void release(double px) {
    if (isPaused || picking != null || _over) return;
    final gm = game.value;
    if (gm == null || !gm.isLoaded) return;
    gm.aimAtPixel(px);
    if (gm.drop()) _haptic(HapticFeedback.selectionClick);
  }

  void _gameOver() {
    if (_over) return;
    _over = true;
    _stopPicking();
    final gm = g;
    final score = gm.scoring.score.value;
    final newBest = score > _best;
    if (newBest) _best = score;
    _haptic(HapticFeedback.heavyImpact);
    emit(ScoreUpdated(score));
    emit(SaveRequested(_save()));
    final top = CreatureCatalog.byLevel(gm.highestLevel.value).name;
    emit(
      GameCompleted(
        won: newBest,
        score: score,
        title: newBest ? 'New best!' : 'Jar full',
        message:
            'Score $score  ·  ${gm.merges.value} merges\n'
            'Biggest friend: $top',
      ),
    );
  }

  Map<String, dynamic> _save() => {
    'best': _best,
    'powerUps': {for (final e in _inventory.entries) e.key.name: e.value},
  };

  @override
  ValueListenable<HudState> get hud => _hud;

  @override
  List<GameAction> get actions => _actions;

  @override
  void pause() {
    super.pause();
    game.value?.paused = true;
  }

  @override
  void resume() {
    super.resume();
    if (!_over) game.value?.paused = false;
  }

  @override
  void restart() {
    _stopPicking();
    _newGame();
  }

  /// A physics run can't be rebuilt exactly, so only best score and
  /// power-ups are kept between visits.
  @override
  Map<String, dynamic>? saveState() => _save();

  @override
  Widget buildView(BuildContext context) => _JarView(session: this);

  @override
  void dispose() {
    final gm = game.value;
    if (gm != null) {
      gm.scoring.score.removeListener(_syncHud);
      gm.nextLevel.removeListener(_syncHud);
      _disposeAfterFrame(gm);
    }
    _hud.dispose();
    super.dispose();
  }
}

const double _rim = 6;

class _JarView extends StatelessWidget {
  const _JarView({required this.session});
  final FluffyMergeSession session;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        const pad = 12.0;
        var w = box.maxWidth - pad * 2;
        var h = w / GameConstants.jarAspect;
        if (h > box.maxHeight - pad * 2) {
          h = box.maxHeight - pad * 2;
          w = h * GameConstants.jarAspect;
        }
        final inner = w - _rim * 2;
        final innerRadius =
            PhysicsConfig.cornerRadius * inner / GameConstants.worldWidth;
        return Center(
          child: SizedBox(
            width: w,
            height: h,
            child: ValueListenableBuilder<FluffyGame?>(
              valueListenable: session.game,
              builder: (context, game, _) {
                if (game == null) return const SizedBox.shrink();
                Offset px(Offset local) => local - const Offset(_rim, _rim);
                return Semantics(
                  container: true,
                  label: 'Jar. Drag to aim, release to drop.',
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: (e) => session.aim(px(e.localPosition).dx),
                    onPointerMove: (e) => session.aim(px(e.localPosition).dx),
                    onPointerUp: (e) {
                      if (session.picking != null) {
                        session.pick(px(e.localPosition));
                      } else {
                        session.release(px(e.localPosition).dx);
                      }
                    },
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(innerRadius + _rim),
                        border: Border.all(
                          color: AppColors.gold.withValues(alpha: 0.85),
                          width: _rim,
                        ),
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFFF7F1E6), Color(0xFFE9DFCB)],
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x66000000),
                            blurRadius: 18,
                            offset: Offset(0, 8),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(innerRadius),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            GameWidget<FluffyGame>(
                              key: ObjectKey(game),
                              game: game,
                            ),
                            Align(
                              alignment: const Alignment(0, -0.62),
                              child: IgnorePointer(
                                child: ValueListenableBuilder<int?>(
                                  valueListenable: game.overflowCountdown,
                                  builder: (context, n, _) => n == null
                                      ? const SizedBox.shrink()
                                      : _Countdown(seconds: n),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _Countdown extends StatelessWidget {
  const _Countdown({required this.seconds});
  final int seconds;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    decoration: BoxDecoration(
      color: AppColors.error.withValues(alpha: 0.9),
      borderRadius: BorderRadius.circular(Radii.pill),
    ),
    child: Text(
      'Too full!  $seconds',
      style: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.5,
      ),
    ),
  );
}
