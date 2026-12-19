import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../../data/skins.dart';
import '../../models/arena_theme.dart';
import '../../models/game_mode.dart';
import '../../models/game_result.dart';
import '../../models/game_settings.dart';
import '../../models/snake_skin.dart';
import '../../services/audio/audio_service.dart';
import '../../services/audio/haptics_service.dart';
import '../camera/game_camera.dart';
import '../systems/mode_rules.dart';
import 'game_events.dart';
import 'game_world.dart';

/// One leaderboard row for the HUD.
class LeaderRow {
  const LeaderRow(this.name, this.length, this.isPlayer, this.color);
  final String name;
  final int length;
  final bool isPlayer;
  final Color color;
}

/// HUD snapshot, published a few times per second (not every frame) so
/// the overlay widgets rebuild rarely.
class HudState {
  const HudState({
    this.score = 0,
    this.length = 0,
    this.rank = 1,
    this.total = 1,
    this.leaders = const [],
    this.timeLeft,
    this.elapsed = 0,
    this.wave = 0,
    this.respawnIn = 0,
    this.boostAvailable = false,
    this.kills = 0,
  });

  final int score;
  final int length;
  final int rank;
  final int total;
  final List<LeaderRow> leaders;
  final double? timeLeft;
  final double elapsed;
  final int wave;
  final double respawnIn;
  final bool boostAvailable;
  final int kills;
}

/// Bridges the pure [GameWorld] to Flutter: frame stepping with an
/// optional 60 FPS cap, camera, HUD snapshots, sound and haptics.
class GameController {
  GameController({
    required this.mode,
    required this.difficulty,
    required this.settings,
    required SnakeSkin skin,
    required this.arena,
    required this.audio,
    required this.haptics,
    int? seed,
    int timeChallengeSeconds = 120,
  }) {
    final rules = ModeRules.of(
      mode,
      difficulty,
      timeChallengeSeconds: timeChallengeSeconds,
    );
    world = GameWorld(
      rules: rules,
      playerSkin: skin,
      aiSkins: kSkins.where((s) => s.id != skin.id).toList(),
      foodPalette: [for (final c in arena.foodColors) c.toARGB32()],
      seed: seed,
      onEvent: _onEvent,
    );
    world.particles.density = switch (settings.graphics) {
      GraphicsQuality.low => 0.0,
      GraphicsQuality.medium => 0.6,
      GraphicsQuality.high => 1.0,
    };
    if (settings.reducedMotion) world.particles.density *= 0.5;
    camera.reducedMotion = settings.reducedMotion;
    camera.snapTo(world.player.headX, world.player.headY);
    world.player.turnSkill = 0.88 + settings.joystickSensitivity * 0.3;
  }

  final GameMode mode;
  final Difficulty difficulty;
  final GameSettings settings;
  final ArenaTheme arena;
  final AudioService audio;
  final HapticsService haptics;
  late final GameWorld world;
  final GameCamera camera = GameCamera();

  /// Ticks every rendered frame; the painter listens to it.
  final ValueNotifier<int> frame = ValueNotifier(0);
  final ValueNotifier<HudState> hud = ValueNotifier(const HudState());
  final ValueNotifier<String?> banner = ValueNotifier(null);

  Size screen = const Size(390, 844);
  Duration _last = Duration.zero;
  double _sinceRender = 0;
  double _hudTimer = 0;
  double _bannerTimer = 0;
  double? _inputAngle;
  bool _boost = false;
  bool _gameOverHandled = false;
  VoidCallback? onGameOver;

  bool get paused => world.paused;

  void setPaused(bool p) {
    world.paused = p;
    if (p) _boost = false;
    world.setPlayerInput(angle: null, boost: false);
    _last = Duration.zero;
  }

  void steer(double angle) => _inputAngle = angle;
  void setBoost(bool on) => _boost = on;

  /// Called by the screen's Ticker with the elapsed time.
  void tick(Duration elapsed) {
    if (_last == Duration.zero) {
      _last = elapsed;
      return;
    }
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    _sinceRender += dt;
    // Battery mode: simulate/render at most 60 times a second on 120 Hz.
    if (settings.fps == FpsPreference.battery60 &&
        _sinceRender < 1 / 60 - 0.002) {
      return;
    }
    step(_sinceRender);
    _sinceRender = 0;
  }

  /// Advances the simulation by [dt] seconds (also used by tests).
  void step(double dt) {
    if (world.paused) return;
    world.setPlayerInput(angle: _inputAngle, boost: _boost);
    _inputAngle = null;
    world.update(dt);
    final p = world.player;
    camera.update(
      targetX: p.headX,
      targetY: p.headY,
      snakeRadius: p.radius,
      screenW: screen.width,
      screenH: screen.height,
      dt: dt,
    );
    frame.value++;

    _hudTimer -= dt;
    if (_hudTimer <= 0) {
      _hudTimer = 0.12;
      _publishHud();
    }
    if (_bannerTimer > 0) {
      _bannerTimer -= dt;
      if (_bannerTimer <= 0) banner.value = null;
    }
    if (world.isOver && !_gameOverHandled) {
      _gameOverHandled = true;
      _publishHud();
      onGameOver?.call();
    }
  }

  void _publishHud() {
    final w = world;
    final p = w.player;
    final leaders = <LeaderRow>[];
    for (var i = 0; i < w.ranking.length && i < 5; i++) {
      final s = w.ranking[i];
      leaders.add(LeaderRow(s.name, s.count, s.isPlayer, s.skin.primary));
    }
    hud.value = HudState(
      score: w.score,
      length: p.alive ? p.count : 0,
      rank: w.rank,
      total: w.ranking.length,
      leaders: leaders,
      timeLeft: w.rules.timeLimit == null ? null : w.timeLeft,
      elapsed: w.time,
      wave: w.rules.waves ? w.wave : (w.rules.escalates ? w.level + 1 : 0),
      respawnIn: p.alive ? 0 : w.respawnTimer,
      boostAvailable: p.mass > 14,
      kills: w.kills,
    );
  }

  void showBanner(String text, [double seconds = 1.8]) {
    banner.value = text;
    _bannerTimer = seconds;
  }

  void _onEvent(GameEvent e) {
    switch (e.type) {
      case GameEventType.eat:
        audio.play(Sfx.eat);
      case GameEventType.growth:
        audio.play(Sfx.grow);
        haptics.tick();
      case GameEventType.boostStart:
        audio.play(Sfx.boost);
        haptics.light();
      case GameEventType.kill:
        audio.play(Sfx.kill);
        haptics.medium();
        camera.addShake(0.35);
        showBanner('ELIMINATED!  +100');
      case GameEventType.snakeDeath:
        audio.play(Sfx.crash);
      case GameEventType.playerDeath:
        audio.play(Sfx.crash);
        haptics.heavy();
        camera.addShake(1);
        if (world.rules.playerRespawns) {
          showBanner(
            world.rules.respawnPenaltySeconds > 0
                ? 'CRASHED!  −${world.rules.respawnPenaltySeconds.round()}s'
                : 'CRASHED!',
            1.4,
          );
        }
      case GameEventType.playerRespawn:
        haptics.light();
      case GameEventType.waveStart:
        audio.play(Sfx.wave);
        showBanner(world.rules.waves ? 'WAVE ${e.value}' : 'LEVEL ${e.value}');
      case GameEventType.timeWarning:
        audio.play(Sfx.wave);
        showBanner('10 SECONDS LEFT');
      case GameEventType.rankUp:
        audio.play(Sfx.achievement);
        haptics.medium();
        showBanner("YOU'RE #1!");
      case GameEventType.gameOver:
        audio.play(Sfx.gameOver);
    }
  }

  GameResult buildResult() {
    final w = world;
    return GameResult(
      mode: mode,
      difficulty: difficulty,
      score: w.score,
      length: w.player.alive ? w.player.count : 0,
      maxLength: w.maxLength,
      survivalSeconds: w.survivalTime,
      bestRank: w.bestRank == 999 ? 0 : w.bestRank,
      foodEaten: w.foodEaten,
      kills: w.kills,
      boostSeconds: w.boostSeconds,
      wave: w.wave,
      died: w.deaths > 0,
      aiCount: w.rules.aiCount,
      crashes: w.deaths,
      killedBy: w.deaths > 0 ? w.lastKilledBy : null,
      hitWall: w.deaths > 0 && w.lastDeathByWall,
    );
  }

  void dispose() {
    frame.dispose();
    hud.dispose();
    banner.dispose();
  }
}
