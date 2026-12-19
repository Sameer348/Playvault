// Ported from arrow_escape_puzzle (same author). Pure Dart.
/// World definitions. Pure Dart.
library;

const int kLevelsPerWorld = 100;
const int kWorldCount = 10;
const int kTotalLevels = kLevelsPerWorld * kWorldCount;

class WorldModel {
  const WorldModel({
    required this.id,
    required this.name,
    required this.tagline,
  });

  /// 1-based world number.
  final int id;
  final String name;
  final String tagline;

  int get firstLevel => (id - 1) * kLevelsPerWorld + 1;
  int get lastLevel => id * kLevelsPerWorld;

  bool containsLevel(int levelId) =>
      levelId >= firstLevel && levelId <= lastLevel;
}

const List<WorldModel> kWorlds = [
  WorldModel(id: 1, name: 'Beginner', tagline: 'Small grids, simple paths'),
  WorldModel(id: 2, name: 'Easy', tagline: 'More arrows, basic blocking'),
  WorldModel(id: 3, name: 'Normal', tagline: 'Larger boards'),
  WorldModel(id: 4, name: 'Intermediate', tagline: 'Chains of blockers'),
  WorldModel(id: 5, name: 'Advanced', tagline: 'Complex patterns'),
  WorldModel(id: 6, name: 'Expert', tagline: 'Dense, long dependencies'),
  WorldModel(id: 7, name: 'Master', tagline: 'Tricky removal orders'),
  WorldModel(id: 8, name: 'Challenge', tagline: 'Complex configurations'),
  WorldModel(id: 9, name: 'Extreme', tagline: 'Very dense puzzles'),
  WorldModel(id: 10, name: 'Ultimate', tagline: 'Maximum complexity'),
];

/// World that contains [levelId] (clamped to the valid range).
WorldModel worldForLevel(int levelId) {
  final index = ((levelId - 1) ~/ kLevelsPerWorld).clamp(0, kWorldCount - 1);
  return kWorlds[index];
}

/// 1-based position of [levelId] inside its world.
int levelNumberInWorld(int levelId) => (levelId - 1) % kLevelsPerWorld + 1;
