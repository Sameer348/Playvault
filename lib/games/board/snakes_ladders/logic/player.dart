// Ported from hiss_and_climb (same author). Pure Dart.
/// Player definitions and per-game player state. Pure Dart, no Flutter.
library;

enum PlayerType { human, ai }

enum AiDifficulty { easy, medium, hard }

/// The four token colours, matching the supplied pawn sprites.
enum TokenColor { red, blue, yellow, green }

/// What the user picked on the player-selection screen.
class PlayerSpec {
  const PlayerSpec({
    required this.name,
    required this.color,
    this.type = PlayerType.human,
    this.difficulty = AiDifficulty.medium,
  });

  /// Optional display label. Stays on the device; empty means "use default".
  final String name;
  final TokenColor color;
  final PlayerType type;
  final AiDifficulty difficulty;

  bool get isAi => type == PlayerType.ai;

  PlayerSpec copyWith({
    String? name,
    TokenColor? color,
    PlayerType? type,
    AiDifficulty? difficulty,
  }) => PlayerSpec(
    name: name ?? this.name,
    color: color ?? this.color,
    type: type ?? this.type,
    difficulty: difficulty ?? this.difficulty,
  );

  Map<String, Object?> toJson() => {
    'name': name,
    'color': color.name,
    'type': type.name,
    'difficulty': difficulty.name,
  };

  factory PlayerSpec.fromJson(Map<String, Object?> j) => PlayerSpec(
    name: (j['name'] as String?) ?? '',
    color: TokenColor.values.byName(j['color'] as String),
    type: PlayerType.values.byName(j['type'] as String),
    difficulty: AiDifficulty.values.byName(j['difficulty'] as String),
  );
}

/// Mutable state of one player during a game. Only the [GameEngine]
/// changes it; the UI reads it.
class PlayerState {
  PlayerState(this.spec);

  final PlayerSpec spec;

  /// 0 = waiting at the start pad, 1..100 = board cell.
  int position = 0;

  /// Action Mode: the player's next turn is skipped.
  bool skipNext = false;

  /// Action Mode: blocks the next snake bite.
  int shields = 0;

  /// Action Mode: lucky-star charges that allow re-rolling a throw.
  int rerolls = 0;

  int laddersClimbed = 0;
  int snakesHit = 0;
  int sixesRolled = 0;
  int rolls = 0;

  Map<String, Object?> toJson() => {
    'spec': spec.toJson(),
    'position': position,
    'skipNext': skipNext,
    'shields': shields,
    'rerolls': rerolls,
    'ladders': laddersClimbed,
    'snakes': snakesHit,
    'sixes': sixesRolled,
    'rolls': rolls,
  };

  factory PlayerState.fromJson(Map<String, Object?> j) {
    final p = PlayerState(
      PlayerSpec.fromJson((j['spec'] as Map).cast<String, Object?>()),
    );
    p.position = j['position'] as int;
    p.skipNext = j['skipNext'] as bool;
    p.shields = j['shields'] as int;
    p.rerolls = j['rerolls'] as int;
    p.laddersClimbed = j['ladders'] as int;
    p.snakesHit = j['snakes'] as int;
    p.sixesRolled = j['sixes'] as int;
    p.rolls = j['rolls'] as int;
    return p;
  }
}
