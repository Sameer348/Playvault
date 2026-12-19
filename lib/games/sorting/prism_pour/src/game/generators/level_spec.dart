import '../models/bottle.dart';
import '../models/level.dart';

/// Total number of shipped levels.
const int kLevelCount = 1000;

/// Maximum distinct liquid colours used by any level (palette size).
const int kMaxColors = 12;

/// Parameters that describe how a given level number should be built.
/// Difficulty grows gradually through the tiers.
class LevelSpec {
  const LevelSpec({
    required this.id,
    required this.difficulty,
    required this.colors,
    required this.capacity,
    required this.empties,
    required this.shape,
    required this.hidden,
    required this.miniVial,
    required this.tinted,
    required this.challenge,
    required this.milestone,
    required this.minSolution,
  });

  final int id;
  final Difficulty difficulty;
  final int colors;
  final int capacity;
  final int empties;
  final BottleShape shape;
  final bool hidden;

  /// Adds a capacity-2 vial.
  final bool miniVial;

  /// Adds a tinted bottle that only accepts one colour.
  final bool tinted;
  final bool challenge;

  /// Milestone levels pick the most demanding of several candidates.
  final bool milestone;

  /// Reject candidates whose solution is shorter than this (too trivial).
  final int minSolution;

  bool get special => miniVial || tinted;

  static Difficulty difficultyFor(int id) {
    if (id <= 20) return Difficulty.beginner;
    if (id <= 100) return Difficulty.easy;
    if (id <= 300) return Difficulty.medium;
    if (id <= 550) return Difficulty.hard;
    if (id <= 800) return Difficulty.expert;
    return Difficulty.master;
  }

  static int _lerp(int id, int a, int b, int from, int to) {
    final t = (id - a) / (b - a);
    return (from + (to - from) * t).round();
  }

  factory LevelSpec.forLevel(int id) {
    final d = difficultyFor(id);
    final (int base, int floor) = switch (d) {
      Difficulty.beginner => (_lerp(id, 1, 20, 2, 4), 2),
      Difficulty.easy => (_lerp(id, 21, 100, 4, 6), 4),
      Difficulty.medium => (_lerp(id, 101, 300, 6, 8), 6),
      Difficulty.hard => (_lerp(id, 301, 550, 8, 10), 7),
      Difficulty.expert => (_lerp(id, 551, 800, 9, 11), 9),
      Difficulty.master => (_lerp(id, 801, 1000, 10, 12), 10),
    };
    // Small deterministic wiggle so consecutive levels feel different.
    var colors = base - ((id * 7) % 5 == 0 ? 1 : 0);
    if (colors < floor) colors = floor;
    if (colors > kMaxColors) colors = kMaxColors;

    final capacity = switch (d) {
      Difficulty.expert when id % 3 == 0 => 5,
      Difficulty.master when id.isEven => 5,
      _ => 4,
    };
    final shape = capacity == 5
        ? BottleShape.cylinder
        : (((id - 1) ~/ 10).isEven ? BottleShape.classic : BottleShape.flask);

    final special = id >= 40 && id % 7 == 5;
    final challenge = id >= 25 && id % 25 == 0;
    final milestone = id % 100 == 0 || id == 250 || id == 750;
    final minSolution = switch (d) {
      Difficulty.beginner => colors + 1,
      Difficulty.easy => colors * 2,
      Difficulty.medium => (colors * 2.2).round(),
      Difficulty.hard => (colors * 2.4).round(),
      Difficulty.expert => (colors * 2.5).round(),
      Difficulty.master => (colors * 2.6).round(),
    };
    return LevelSpec(
      id: id,
      difficulty: d,
      colors: colors,
      capacity: capacity,
      empties: 2,
      shape: shape,
      hidden: id >= 30 && id % 4 == 3,
      miniVial: special && (id ~/ 7).isEven,
      tinted: special && (id ~/ 7).isOdd,
      challenge: challenge,
      milestone: milestone,
      minSolution: minSolution,
    );
  }
}
