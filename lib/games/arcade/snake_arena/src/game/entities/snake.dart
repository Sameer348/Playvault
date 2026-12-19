import 'dart:math' as math;
import 'dart:typed_data';

import '../../core/constants/game_constants.dart';
import '../../models/snake_skin.dart';
import '../ai/ai_brain.dart';

/// A snake: a head steered by input/AI and a body that follows it like a
/// rope ("follow the leader"), giving smooth natural curves.
class Snake {
  Snake({
    required this.id,
    required this.name,
    required this.skin,
    required this.isPlayer,
    required double x,
    required double y,
    required this.angle,
    double mass = GameConstants.startMass,
    this.brain,
  }) : mass = mass,
       targetAngle = angle {
    _radius = GameConstants.radiusForMass(mass);
    _resizeTo(GameConstants.segmentsForMass(mass));
    final sp = spacing;
    for (var i = 0; i < count; i++) {
      xs[i] = x - math.cos(angle) * sp * i;
      ys[i] = y - math.sin(angle) * sp * i;
    }
    blink = 1.5 + (id % 7) * 0.4;
  }

  final int id;
  final String name;
  SnakeSkin skin;
  final bool isPlayer;
  AiBrain? brain;

  Float64List xs = Float64List(64);
  Float64List ys = Float64List(64);
  int count = 0;

  double angle;
  double targetAngle;
  double mass;
  bool boosting = false;
  bool wantsBoost = false;
  bool alive = true;

  /// Seconds of spawn protection left (cannot die, others pass through).
  double shield = 0;
  double age = 0;
  double boostSeconds = 0;
  int kills = 0;
  int foodEaten = 0;
  int score = 0;
  int maxLength = 0;

  /// Turning-rate multiplier (player sensitivity / AI skill).
  double turnSkill = 1;

  /// Eye blink timer and the point the eyes look at.
  double blink = 0;
  double lookX = 0, lookY = 0;

  double _radius = 11;
  double _boostDrop = 0;

  double get radius => _radius;
  double get spacing => _radius * 0.52;
  double get headX => xs[0];
  double get headY => ys[0];
  int get length => count;

  double get speed =>
      boosting ? GameConstants.boostSpeed : GameConstants.baseSpeed;

  double get turnRate {
    final t = GameConstants.baseTurnRate - (_radius - 11) * 0.11;
    return (t < GameConstants.minTurnRate ? GameConstants.minTurnRate : t) *
        turnSkill *
        (boosting ? 0.85 : 1);
  }

  void _resizeTo(int n) {
    if (n > xs.length) {
      var cap = xs.length;
      while (cap < n) {
        cap *= 2;
      }
      final nx = Float64List(cap), ny = Float64List(cap);
      nx.setRange(0, count, xs);
      ny.setRange(0, count, ys);
      xs = nx;
      ys = ny;
    }
    if (n > count) {
      final tx = count == 0 ? 0.0 : xs[count - 1];
      final ty = count == 0 ? 0.0 : ys[count - 1];
      for (var i = count; i < n; i++) {
        xs[i] = tx;
        ys[i] = ty;
      }
    }
    count = n;
  }

  /// Advances heading, head and body. [onBoostDrop] receives the tail
  /// position whenever boosting sheds a little mass as food.
  void update(
    double dt,
    void Function(Snake s, double x, double y, double value)? onBoostDrop,
  ) {
    age += dt;
    if (shield > 0) shield -= dt;
    blink -= dt;
    if (blink < -0.14) blink = 2 + (id * 7919 % 1000) / 400.0;

    // Boost only while there is mass to spend.
    boosting = wantsBoost && mass > GameConstants.minBoostMass;
    if (boosting) {
      boostSeconds += dt;
      final spend = GameConstants.boostMassPerSecond * dt;
      mass -= spend;
      _boostDrop += spend;
      if (_boostDrop >= 1.2 && onBoostDrop != null) {
        onBoostDrop(this, xs[count - 1], ys[count - 1], _boostDrop * 0.75);
        _boostDrop = 0;
      }
    }

    // Turn toward the target heading at a limited rate.
    var diff = targetAngle - angle;
    while (diff > math.pi) {
      diff -= 2 * math.pi;
    }
    while (diff < -math.pi) {
      diff += 2 * math.pi;
    }
    final maxTurn = turnRate * dt;
    angle += diff.clamp(-maxTurn, maxTurn);
    if (angle > math.pi) angle -= 2 * math.pi;
    if (angle < -math.pi) angle += 2 * math.pi;

    // Size follows mass smoothly.
    final targetR = GameConstants.radiusForMass(mass);
    _radius += (targetR - _radius) * (dt * 3).clamp(0.0, 1.0);
    final want = GameConstants.segmentsForMass(mass);
    if (want != count) {
      // Grow/shrink one segment at a time for a smooth animation.
      _resizeTo(want > count ? count + 1 : count - 1);
    }
    if (count > maxLength) maxLength = count;

    final step = speed * dt;
    xs[0] += math.cos(angle) * step;
    ys[0] += math.sin(angle) * step;
    _follow();
  }

  void _follow() {
    final sp = spacing;
    for (var i = 1; i < count; i++) {
      final dx = xs[i] - xs[i - 1];
      final dy = ys[i] - ys[i - 1];
      final d2 = dx * dx + dy * dy;
      if (d2 > sp * sp) {
        final d = math.sqrt(d2);
        final k = sp / d;
        xs[i] = xs[i - 1] + dx * k;
        ys[i] = ys[i - 1] + dy * k;
      }
    }
  }

  void addMass(double v) => mass += v;
}
