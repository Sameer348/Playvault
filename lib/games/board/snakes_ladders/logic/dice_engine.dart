// Ported from hiss_and_climb (same author). Pure Dart.
import 'dart:math';

/// Source of dice values. Kept apart from presentation so the game can be
/// driven deterministically in tests.
abstract class DiceEngine {
  int roll();
}

/// Fair six-sided die backed by the platform's cryptographically secure RNG.
class SecureDice implements DiceEngine {
  SecureDice([Random? random]) : _random = random ?? Random.secure();
  final Random _random;

  @override
  int roll() => _random.nextInt(6) + 1;
}

/// Replays a fixed list of values (cycling) — for tests and demos.
class ScriptedDice implements DiceEngine {
  ScriptedDice(this.values) : assert(values.isNotEmpty);
  final List<int> values;
  int _i = 0;

  @override
  int roll() {
    final v = values[_i % values.length];
    _i++;
    if (v < 1 || v > 6) throw ArgumentError('dice value $v out of range');
    return v;
  }
}
