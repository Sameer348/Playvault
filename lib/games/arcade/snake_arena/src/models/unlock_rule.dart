import 'game_stats.dart';

/// What a player must achieve, locally, to unlock a skin or arena.
enum UnlockKind {
  free,
  bestScore,
  totalFood,
  gamesPlayed,
  totalKills,
  longestSnake,
  survivalSeconds,
  achievements,
  dailyChallenges,
  achievement,
}

class UnlockRule {
  const UnlockRule(this.kind, [this.value = 0, this.achievementId]);
  const UnlockRule.free() : this(UnlockKind.free);

  final UnlockKind kind;
  final int value;
  final String? achievementId;

  int progress(GameStats s) => switch (kind) {
    UnlockKind.free => 0,
    UnlockKind.bestScore => s.bestScore,
    UnlockKind.totalFood => s.totalFood,
    UnlockKind.gamesPlayed => s.gamesPlayed,
    UnlockKind.totalKills => s.totalKills,
    UnlockKind.longestSnake => s.longestSnake,
    UnlockKind.survivalSeconds => s.bestSurvivalSeconds,
    UnlockKind.achievements => s.achievements.length,
    UnlockKind.dailyChallenges => s.dailyChallengesCompleted,
    UnlockKind.achievement => s.achievements.contains(achievementId) ? 1 : 0,
  };

  int get target => kind == UnlockKind.achievement ? 1 : value;

  bool isMet(GameStats s) => kind == UnlockKind.free || progress(s) >= target;

  String describe([String? achievementTitle]) => switch (kind) {
    UnlockKind.free => 'Unlocked',
    UnlockKind.bestScore => 'Reach a best score of $value',
    UnlockKind.totalFood => 'Collect $value orbs in total',
    UnlockKind.gamesPlayed => 'Play $value games',
    UnlockKind.totalKills => 'Eliminate $value snakes in total',
    UnlockKind.longestSnake => 'Grow a snake $value segments long',
    UnlockKind.survivalSeconds =>
      'Survive ${value ~/ 60}:${(value % 60).toString().padLeft(2, '0')} in one game',
    UnlockKind.achievements => 'Earn $value achievements',
    UnlockKind.dailyChallenges => 'Complete $value daily challenges',
    UnlockKind.achievement => 'Earn "${achievementTitle ?? achievementId}"',
  };
}
