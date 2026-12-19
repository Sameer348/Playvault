// Ported from hiss_and_climb (same author). Pure Dart.
/// Rules for one game. Themes never change these.
library;

enum GameMode { classic, action }

/// What happens when a roll would carry a token past square 100.
enum OvershootRule {
  /// Traditional default: the token does not move; exact roll required.
  stay,

  /// The token walks to 100 and bounces back the extra squares.
  bounce,
}

class GameRules {
  const GameRules({
    this.mode = GameMode.classic,
    this.extraTurnOnSix = true,
    this.overshoot = OvershootRule.stay,
  });

  final GameMode mode;

  /// Rolling a 6 grants another roll.
  final bool extraTurnOnSix;

  /// Exact landing on 100 is always required; this picks stay vs bounce.
  final OvershootRule overshoot;

  bool get isAction => mode == GameMode.action;

  GameRules copyWith({
    GameMode? mode,
    bool? extraTurnOnSix,
    OvershootRule? overshoot,
  }) => GameRules(
    mode: mode ?? this.mode,
    extraTurnOnSix: extraTurnOnSix ?? this.extraTurnOnSix,
    overshoot: overshoot ?? this.overshoot,
  );

  Map<String, Object?> toJson() => {
    'mode': mode.name,
    'six': extraTurnOnSix,
    'overshoot': overshoot.name,
  };

  factory GameRules.fromJson(Map<String, Object?> j) => GameRules(
    mode: GameMode.values.byName(j['mode'] as String),
    extraTurnOnSix: j['six'] as bool,
    overshoot: OvershootRule.values.byName(j['overshoot'] as String),
  );
}
