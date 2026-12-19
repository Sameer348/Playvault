import '../models/board.dart';
import '../models/bottle.dart';

/// Hand-designed tutorial levels. Each string is one bottle, bottom → top,
/// using letters a.. for colours. They are still validated by the solver.
const Map<int, List<String>> _curated = {
  // 1: one pour to learn the basics, then two more to finish.
  1: ['aabb', 'bbaa', ''],
  // 2: two colours, two empty bottles.
  2: ['abab', 'baba', '', ''],
  // 3: three colours.
  3: ['abca', 'bcab', 'cabc', '', ''],
  // 4: three colours, uneven runs.
  4: ['aabc', 'cbba', 'bcac', '', ''],
  // 5: four colours, a proper puzzle.
  5: ['abcd', 'dcba', 'bdac', 'cadb', '', ''],
};

/// Returns the curated board for [id], or null if the level is generated.
Board? curatedLevel(int id) {
  final spec = _curated[id];
  if (spec == null) return null;
  return Board([
    for (final s in spec)
      Bottle(
        capacity: 4,
        layers: [for (final ch in s.codeUnits) Layer(ch - 97)],
      ),
  ]);
}

/// Ids of all curated levels.
Iterable<int> get curatedLevelIds => _curated.keys;
