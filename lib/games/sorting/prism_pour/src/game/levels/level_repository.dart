import 'dart:convert';

import '../models/level.dart';

/// Immutable collection of all bundled levels. Parsing is pure Dart; the
/// app loads the JSON from the asset bundle (see `AppServices`).
class LevelRepository {
  LevelRepository(List<LevelConfig> levels)
    : levels = List.unmodifiable(levels);

  factory LevelRepository.fromJsonString(String source) {
    final j = jsonDecode(source) as Map<String, Object?>;
    return LevelRepository([
      for (final l in j['levels'] as List)
        LevelConfig.fromJson((l as Map).cast()),
    ]);
  }

  final List<LevelConfig> levels;

  int get count => levels.length;

  /// 1-based lookup, clamped to the available range.
  LevelConfig level(int id) => levels[(id - 1).clamp(0, levels.length - 1)];

  /// First level id of each difficulty tier.
  Map<Difficulty, int> get tierStarts {
    final m = <Difficulty, int>{};
    for (final l in levels) {
      m.putIfAbsent(l.difficulty, () => l.id);
    }
    return m;
  }
}
