import 'package:offline_games_platform/games/arcade/snake_arena/src/data/arenas.dart';
import 'package:offline_games_platform/games/arcade/snake_arena/src/data/skins.dart';
import 'package:offline_games_platform/games/arcade/snake_arena/src/game/engine/game_world.dart';
import 'package:offline_games_platform/games/arcade/snake_arena/src/game/systems/mode_rules.dart';
import 'package:offline_games_platform/games/arcade/snake_arena/src/models/game_mode.dart';

GameWorld makeWorld(
  int? ai, {
  GameMode mode = GameMode.classic,
  Difficulty d = Difficulty.normal,
  int seed = 1,
  int? foodTarget,
}) => GameWorld(
  rules: ModeRules.of(mode, d, aiOverride: ai, timeChallengeSeconds: 60),
  playerSkin: kSkins.first,
  aiSkins: kSkins.skip(1).toList(),
  foodPalette: [for (final c in kArenas.first.foodColors) c.toARGB32()],
  seed: seed,
  foodTarget: foodTarget,
);

/// Runs the world for [seconds] at 60 Hz.
void run(GameWorld w, double seconds, {bool shieldPlayer = false}) {
  final frames = (seconds * 60).round();
  for (var i = 0; i < frames; i++) {
    if (shieldPlayer) w.player.shield = 1;
    w.update(1 / 60);
  }
}
