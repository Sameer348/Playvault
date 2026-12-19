import 'board.dart';

/// Difficulty tiers, in order of progression.
enum Difficulty {
  beginner('Beginner'),
  easy('Easy'),
  medium('Medium'),
  hard('Hard'),
  expert('Expert'),
  master('Master');

  const Difficulty(this.label);
  final String label;
}

/// Special rules a level may use. Several can be combined.
enum LevelMode {
  classic,

  /// Lower layers start hidden and are revealed when they reach the top.
  hidden,

  /// Contains special bottles (mini vials, tinted bottles).
  special,

  /// A move limit applies.
  challenge,
}

/// A fully specified, validated level.
class LevelConfig {
  LevelConfig({
    required this.id,
    required this.difficulty,
    required this.board,
    required this.solution,
    this.modes = const {LevelMode.classic},
    this.moveLimit,
    this.curated = false,
  });

  /// 1-based level number.
  final int id;
  final Difficulty difficulty;
  final Board board;

  /// A verified solution (sequence of moves that solves [board]).
  final List<Move> solution;
  final Set<LevelMode> modes;

  /// Only set for challenge levels.
  final int? moveLimit;

  /// Hand-designed rather than procedurally generated.
  final bool curated;

  bool get isHidden => modes.contains(LevelMode.hidden);
  bool get isSpecial => modes.contains(LevelMode.special);
  bool get isChallenge => modes.contains(LevelMode.challenge);

  /// Par used for the star rating.
  int get par => solution.length;

  int get colorCount => board.colorCount;

  Map<String, Object?> toJson() => {
    'id': id,
    'd': difficulty.index,
    'm': [for (final m in modes) m.index],
    if (moveLimit != null) 'lim': moveLimit,
    if (curated) 'cur': 1,
    'b': board.toJson(),
    's': solution.map((m) => m.encode()).join(','),
  };

  factory LevelConfig.fromJson(Map<String, Object?> j) {
    final sol = (j['s'] as String?) ?? '';
    return LevelConfig(
      id: j['id'] as int,
      difficulty: Difficulty.values[j['d'] as int],
      modes: {
        for (final m in (j['m'] as List).cast<int>()) LevelMode.values[m],
      },
      moveLimit: j['lim'] as int?,
      curated: j['cur'] == 1,
      board: Board.fromJson(j['b'] as List<Object?>),
      solution: sol.isEmpty
          ? const []
          : sol.split(',').map(Move.decode).toList(),
    );
  }
}
