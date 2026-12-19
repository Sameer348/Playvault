/// Lifetime progress, kept only on this device.
class GameStats {
  GameStats({
    this.bestScore = 0,
    this.gamesPlayed = 0,
    this.totalFood = 0,
    this.totalKills = 0,
    this.longestSnake = 0,
    this.totalSurvivalSeconds = 0,
    this.bestSurvivalSeconds = 0,
    this.highestRank = 0,
    this.dailyChallengesCompleted = 0,
    Map<String, int>? bestByMode,
    Set<String>? achievements,
  }) : bestByMode = bestByMode ?? {},
       achievements = achievements ?? {};

  int bestScore;
  int gamesPlayed;
  int totalFood;
  int totalKills;
  int longestSnake;
  int totalSurvivalSeconds;
  int bestSurvivalSeconds;

  /// Best leaderboard position ever reached (1 = first). 0 = never played.
  int highestRank;
  int dailyChallengesCompleted;
  final Map<String, int> bestByMode;
  final Set<String> achievements;

  Map<String, Object?> toJson() => {
    'bestScore': bestScore,
    'gamesPlayed': gamesPlayed,
    'totalFood': totalFood,
    'totalKills': totalKills,
    'longestSnake': longestSnake,
    'totalSurvivalSeconds': totalSurvivalSeconds,
    'bestSurvivalSeconds': bestSurvivalSeconds,
    'highestRank': highestRank,
    'dailyChallengesCompleted': dailyChallengesCompleted,
    'bestByMode': bestByMode,
    'achievements': achievements.toList(),
  };

  factory GameStats.fromJson(Map<String, Object?> j) {
    int i(String k) => (j[k] as num?)?.toInt() ?? 0;
    final modes = <String, int>{};
    final rawModes = j['bestByMode'];
    if (rawModes is Map) {
      rawModes.forEach((k, v) {
        if (k is String && v is num) modes[k] = v.toInt();
      });
    }
    final ach = <String>{};
    final rawAch = j['achievements'];
    if (rawAch is List) ach.addAll(rawAch.whereType<String>());
    return GameStats(
      bestScore: i('bestScore'),
      gamesPlayed: i('gamesPlayed'),
      totalFood: i('totalFood'),
      totalKills: i('totalKills'),
      longestSnake: i('longestSnake'),
      totalSurvivalSeconds: i('totalSurvivalSeconds'),
      bestSurvivalSeconds: i('bestSurvivalSeconds'),
      highestRank: i('highestRank'),
      dailyChallengesCompleted: i('dailyChallengesCompleted'),
      bestByMode: modes,
      achievements: ach,
    );
  }
}
