import '../../models/game_mode.dart';

enum AiPersonality {
  aggressive,
  defensive,
  foodHunter,
  passive,
  competitive,
  strategic,
}

/// Behaviour weights for each personality.
class PersonalityTraits {
  const PersonalityTraits({
    required this.aggression,
    required this.caution,
    required this.greed,
    required this.boostTendency,
    required this.playerFocus,
    this.encircles = false,
    this.contestsFood = false,
  });

  /// Chance to start hunting a nearby snake when it is a viable target.
  final double aggression;

  /// How strongly danger is weighted and how early bigger snakes are fled.
  final double caution;

  /// Range multiplier and value bias for food seeking.
  final double greed;

  /// Willingness to boost for food or attacks.
  final double boostTendency;

  /// Extra preference for picking the player as a target.
  final double playerFocus;

  /// Strategic AIs try to circle smaller snakes instead of charging.
  final bool encircles;

  /// Competitive AIs race the player (or leader) to the same food.
  final bool contestsFood;

  static PersonalityTraits of(AiPersonality p) => switch (p) {
    AiPersonality.aggressive => const PersonalityTraits(
      aggression: 0.85,
      caution: 0.6,
      greed: 0.8,
      boostTendency: 0.8,
      playerFocus: 0.7,
    ),
    AiPersonality.defensive => const PersonalityTraits(
      aggression: 0.12,
      caution: 1.5,
      greed: 0.9,
      boostTendency: 0.3,
      playerFocus: 0.1,
    ),
    AiPersonality.foodHunter => const PersonalityTraits(
      aggression: 0.15,
      caution: 1.0,
      greed: 1.6,
      boostTendency: 0.6,
      playerFocus: 0.0,
    ),
    AiPersonality.passive => const PersonalityTraits(
      aggression: 0.0,
      caution: 1.2,
      greed: 0.7,
      boostTendency: 0.05,
      playerFocus: 0.0,
    ),
    AiPersonality.competitive => const PersonalityTraits(
      aggression: 0.5,
      caution: 0.9,
      greed: 1.2,
      boostTendency: 0.6,
      playerFocus: 0.9,
      contestsFood: true,
    ),
    AiPersonality.strategic => const PersonalityTraits(
      aggression: 0.6,
      caution: 1.1,
      greed: 1.0,
      boostTendency: 0.45,
      playerFocus: 0.5,
      encircles: true,
    ),
  };
}

/// Skill knobs that scale with difficulty.
class SkillProfile {
  const SkillProfile({
    required this.reactionTime,
    required this.lookahead,
    required this.awareness,
    required this.aimNoise,
    required this.turnSkill,
    required this.massRange,
    required this.huntScale,
  });

  /// Seconds between decisions.
  final double reactionTime;

  /// How far ahead (world units) danger is probed.
  final double lookahead;

  /// Probability that danger is noticed on a decision.
  final double awareness;

  /// Radians of random steering error.
  final double aimNoise;
  final double turnSkill;

  /// Max extra start mass for spawned snakes.
  final double massRange;

  /// Multiplier on how often rivals start hunting.
  final double huntScale;

  /// [tier] is 0..3 (easy..expert) and may be fractional for gradual
  /// escalation in Endless/Survival.
  static SkillProfile forTier(double tier) {
    final t = tier.clamp(0.0, 3.0);
    double lerp(double a, double b, double c, double d) {
      final pts = [a, b, c, d];
      final i = t.floor().clamp(0, 2);
      final f = t - i;
      return pts[i] + (pts[i + 1] - pts[i]) * f;
    }

    return SkillProfile(
      reactionTime: lerp(0.34, 0.2, 0.12, 0.07),
      lookahead: lerp(130, 210, 290, 370),
      awareness: lerp(0.55, 0.82, 0.95, 1.0),
      aimNoise: lerp(0.55, 0.25, 0.1, 0.03),
      turnSkill: lerp(0.75, 0.9, 1.0, 1.08),
      massRange: lerp(40, 90, 160, 260),
      huntScale: lerp(0.35, 0.7, 1.0, 1.35),
    );
  }

  static double tierOf(Difficulty d) => d.index.toDouble();
}
