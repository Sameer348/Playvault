/// Tunable gameplay constants shared by the engine, AI and tests.
abstract final class GameConstants {
  /// Radius of the circular arena in world units.
  static const double arenaRadius = 2600;

  static const double startMass = 10;
  static const double baseSpeed = 230;
  static const double boostSpeed = 430;

  /// Mass lost per second while boosting.
  static const double boostMassPerSecond = 5.0;
  static const double minBoostMass = 14;

  static const double baseTurnRate = 5.6; // radians / second
  static const double minTurnRate = 2.6;

  static const int foodTarget = 1100;
  static const int foodCapacity = 4000;
  static const int particleCapacity = 700;

  /// Score awarded per unit of food value and per elimination.
  static const int pointsPerFood = 10;
  static const int pointsPerKill = 100;

  /// World units visible across the short side of the screen at start.
  static const double baseViewSpan = 900;

  static double radiusForMass(double mass) {
    final r = 11 + (mass - startMass).clamp(0, double.infinity) * 0.045;
    return r > 34 ? 34 : r;
  }

  static int segmentsForMass(double mass) {
    final n = (8 + mass * 0.42).round();
    return n > 700 ? 700 : n;
  }
}
