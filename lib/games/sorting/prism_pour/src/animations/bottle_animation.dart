import 'dart:math' as math;
import 'dart:ui';

import '../rendering/bottle_visual.dart';

/// Per-bottle animation state that is independent of pouring: lift on
/// selection, invalid-move shake, surface wobble, cork drop, hint pulse,
/// bubbles and hidden-colour reveals. Advanced by [update] every frame.
class BottleAnimState {
  BottleAnimState(this.home);

  /// Displayed resting position (eases toward the layout target so bottles
  /// glide when the layout changes, e.g. after adding an extra bottle).
  Offset home;
  Offset? target;

  double lift = 0;
  double liftTarget = 0;
  double shake = 0; // seconds remaining
  double wobble = 0; // px
  double cork = 0; // 0..1
  bool corkAnimating = false;
  double hint = 0; // seconds remaining
  final List<Bubble> bubbles = [];
  final Map<int, double> reveals = {}; // layer index → progress 0..1

  static final math.Random _rng = math.Random();

  bool get isAnimating =>
      (lift - liftTarget).abs() > 0.002 ||
      shake > 0 ||
      wobble > 0.05 ||
      corkAnimating ||
      hint > 0 ||
      bubbles.isNotEmpty ||
      reveals.isNotEmpty ||
      (target != null && (target! - home).distanceSquared > 0.05);

  void update(
    double dt, {
    required double bottleHeight,
    required double surfaceY,
  }) {
    // Critically-damped-ish approach for lift and position.
    final k = 1 - math.exp(-dt * 16);
    lift += (liftTarget - lift) * k;
    if ((lift - liftTarget).abs() < 0.002) lift = liftTarget;
    if (target != null) {
      home = Offset.lerp(home, target!, 1 - math.exp(-dt * 10))!;
      if ((target! - home).distanceSquared < 0.05) home = target!;
    }
    if (shake > 0) shake = math.max(0, shake - dt);
    if (wobble > 0) wobble = wobble * math.exp(-dt * 3.2) - dt * 0.2;
    if (wobble < 0.05) wobble = 0;
    if (corkAnimating) {
      cork = math.min(1, cork + dt * 2.4);
      if (cork >= 1) corkAnimating = false;
    }
    if (hint > 0) hint = math.max(0, hint - dt);
    for (final b in bubbles) {
      b.y -= b.speed * dt;
      b.x += math.sin(b.y * 0.15) * dt * 0.08;
    }
    bubbles.removeWhere((b) => b.y < surfaceY - 2);
    for (final key in reveals.keys.toList()) {
      final v = reveals[key]! + dt * 1.6;
      if (v >= 1) {
        reveals.remove(key);
      } else {
        reveals[key] = v;
      }
    }
  }

  /// Horizontal offset for the invalid-move shake.
  double get shakeOffset =>
      shake > 0 ? math.sin(shake * 55) * 6 * (shake / 0.35) : 0;

  /// Pulsing 0..1 hint intensity.
  double get hintPulse =>
      hint > 0 ? (0.55 + 0.45 * math.sin(hint * 9)).clamp(0.0, 1.0) : 0;

  void spawnBubbles(double bottleWidth, double bottomY, {int count = 7}) {
    for (var i = 0; i < count; i++) {
      bubbles.add(
        Bubble(
          0.15 + _rng.nextDouble() * 0.7,
          bottomY - _rng.nextDouble() * bottleWidth * 0.8,
          0.6 + _rng.nextDouble() * bottleWidth * 0.045,
          bottleWidth * (0.7 + _rng.nextDouble() * 1.2),
        ),
      );
    }
  }
}
