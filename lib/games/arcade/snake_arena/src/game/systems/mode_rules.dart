import '../../models/game_mode.dart';
import '../ai/ai_personality.dart';

/// Per-mode rules: opponents, timers, respawns and how difficulty grows.
class ModeRules {
  const ModeRules({
    required this.mode,
    required this.difficulty,
    required this.aiCount,
    required this.maxAiCount,
    required this.respawnAi,
    required this.baseTier,
    this.timeLimit,
    this.playerRespawns = false,
    this.respawnPenaltySeconds = 0,
    this.softWalls = false,
    this.escalates = false,
    this.waves = false,
    this.personalities = AiPersonality.values,
    this.survivalPointsPerSecond = 0,
  });

  final GameMode mode;
  final Difficulty difficulty;
  final int aiCount;
  final int maxAiCount;
  final bool respawnAi;
  final double baseTier;

  /// Seconds; null = untimed.
  final double? timeLimit;
  final bool playerRespawns;
  final double respawnPenaltySeconds;

  /// Practice: the arena edge pushes you back instead of killing.
  final bool softWalls;

  /// Endless: opponents get smarter and more numerous each minute.
  final bool escalates;

  /// Survival: opponents arrive in waves.
  final bool waves;
  final List<AiPersonality> personalities;
  final int survivalPointsPerSecond;

  factory ModeRules.of(
    GameMode mode,
    Difficulty d, {
    int timeChallengeSeconds = 120,
    int? aiOverride,
  }) {
    final tier = SkillProfile.tierOf(d);
    final base = switch (mode) {
      GameMode.classic => ModeRules(
        mode: mode,
        difficulty: d,
        aiCount: 14,
        maxAiCount: 14,
        respawnAi: true,
        baseTier: tier,
      ),
      GameMode.endless => ModeRules(
        mode: mode,
        difficulty: d,
        aiCount: 8,
        maxAiCount: 20,
        respawnAi: true,
        baseTier: tier,
        escalates: true,
      ),
      GameMode.timeChallenge => ModeRules(
        mode: mode,
        difficulty: d,
        aiCount: 12,
        maxAiCount: 12,
        respawnAi: true,
        baseTier: tier,
        timeLimit: timeChallengeSeconds.toDouble(),
        playerRespawns: true,
        respawnPenaltySeconds: 5,
      ),
      GameMode.survival => ModeRules(
        mode: mode,
        difficulty: d,
        aiCount: 4,
        maxAiCount: 20,
        respawnAi: false,
        baseTier: tier,
        waves: true,
        survivalPointsPerSecond: 5,
        personalities: const [
          AiPersonality.aggressive,
          AiPersonality.competitive,
          AiPersonality.strategic,
          AiPersonality.foodHunter,
        ],
      ),
      GameMode.practice => ModeRules(
        mode: mode,
        difficulty: Difficulty.easy,
        aiCount: 6,
        maxAiCount: 6,
        respawnAi: true,
        baseTier: 0,
        playerRespawns: true,
        softWalls: true,
        personalities: const [
          AiPersonality.passive,
          AiPersonality.foodHunter,
          AiPersonality.defensive,
        ],
      ),
    };
    if (aiOverride == null) return base;
    return ModeRules(
      mode: base.mode,
      difficulty: base.difficulty,
      aiCount: aiOverride,
      maxAiCount: aiOverride,
      respawnAi: base.respawnAi,
      baseTier: base.baseTier,
      timeLimit: base.timeLimit,
      playerRespawns: base.playerRespawns,
      respawnPenaltySeconds: base.respawnPenaltySeconds,
      softWalls: base.softWalls,
      escalates: base.escalates,
      waves: base.waves,
      personalities: base.personalities,
      survivalPointsPerSecond: base.survivalPointsPerSecond,
    );
  }
}
