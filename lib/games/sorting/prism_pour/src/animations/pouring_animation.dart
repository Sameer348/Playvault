import 'dart:math' as math;

import 'package:flutter/animation.dart';

import '../game/models/bottle.dart';
import '../rendering/bottle_geometry.dart';
import '../rendering/bottle_visual.dart';

/// Pose of the pouring bottle for one frame.
class PourPose {
  const PourPose(this.origin, this.angle, this.lip);
  final Offset origin;
  final double angle;

  /// World position of the pouring lip.
  final Offset lip;
}

/// Timeline of one pour:
///  A  lift & travel to the destination while tilting until the liquid
///     reaches the lip,
///  B  stream: liquid moves, the bottle keeps tilting as it empties (the lip
///     stays pinned above the destination's mouth),
///  C  return home and straighten up while the surfaces settle.
///
/// The game state is already committed when the animation starts; this class
/// only interpolates *visual* quantities, and at t = 1 they equal the real
/// state exactly, so there is never duplicated or missing liquid.
class PourAnimation {
  PourAnimation({
    required this.from,
    required this.to,
    required this.color,
    required this.amount,
    required this.srcBefore,
    required this.dstBefore,
    required this.reducedMotion,
    required this.revealed,
  }) : duration = reducedMotion ? 0.32 : 0.78 + 0.07 * amount;

  final int from, to, color, amount;
  final List<LiquidSegment> srcBefore, dstBefore;
  final bool reducedMotion;
  final bool revealed;
  final double duration;
  double elapsed = 0;
  bool splashedDone = false;

  static const double phaseA = 0.27;
  static const double phaseB = 0.78;

  double get t => (elapsed / duration).clamp(0.0, 1.0);
  bool get done => elapsed >= duration;
  bool get streaming => !reducedMotion && t > phaseA && t < phaseB + 0.02;

  /// Units that have left the source so far.
  double get transferred {
    if (reducedMotion) return Curves.easeInOut.transform(t) * amount;
    if (t <= phaseA) return 0;
    if (t >= phaseB) return amount.toDouble();
    return Curves.easeInOutSine.transform((t - phaseA) / (phaseB - phaseA)) *
        amount;
  }

  /// Units that have arrived in the destination (lags the source slightly,
  /// the time it takes the stream to fall).
  double get received {
    if (reducedMotion) return transferred;
    final lagT = t - 0.05;
    if (lagT <= phaseA) return 0;
    if (lagT >= phaseB) return amount.toDouble();
    return Curves.easeInOutSine.transform((lagT - phaseA) / (phaseB - phaseA)) *
        amount;
  }

  List<LiquidSegment> sourceSegments() {
    final out = List<LiquidSegment>.of(srcBefore);
    var remove = transferred;
    while (remove > 1e-9 && out.isNotEmpty) {
      final last = out.last;
      if (last.amount > remove) {
        out[out.length - 1] = last.withAmount(last.amount - remove);
        remove = 0;
      } else {
        remove -= last.amount;
        out.removeLast();
      }
    }
    return out;
  }

  List<LiquidSegment> destSegments() {
    final add = received;
    final out = List<LiquidSegment>.of(dstBefore);
    if (add <= 1e-9) return out;
    if (out.isNotEmpty && !out.last.hidden && out.last.color == color) {
      out[out.length - 1] = out.last.withAmount(out.last.amount + add);
    } else {
      out.add(LiquidSegment(color, add));
    }
    return out;
  }

  /// +1 pours to the right (clockwise), −1 to the left. The body of the
  /// bottle always ends up toward the screen centre so it stays visible.
  static int direction(Rect dst, double boardWidth) =>
      dst.center.dx > boardWidth / 2 ? 1 : -1;

  /// Where the pouring lip should sit: just above the destination's mouth.
  static Offset lipTarget(Rect src, Rect dst, int dir) => Offset(
    dst.center.dx - dir * dst.width * 0.06,
    dst.top - src.height * 0.27,
  );

  /// Angle (radians, ≥0) at which liquid of [volume] units just reaches the
  /// lip. Found by bisection on a volume-exact surface computation.
  static double lipAngle(
    BottleShape shape,
    Size size,
    int capacity,
    double volume,
  ) {
    final g = BottleGeometry.of(shape, size);
    final pivot = Offset(size.width / 2, size.height / 2);
    final area = volume * g.unitAreaFor(capacity);
    double f(double a) {
      final poly = transformPoints(g.innerPolygon, Offset.zero, a, pivot);
      final level = levelForArea(poly, area);
      final lip = transformPoint(g.pourPointRight, Offset.zero, a, pivot);
      return level - lip.dy; // > 0 → surface still below lip
    }

    var lo = 0.0, hi = 1.95;
    if (f(lo) <= 0) return 0;
    if (f(hi) > 0) return hi;
    for (var i = 0; i < 14; i++) {
      final mid = (lo + hi) / 2;
      if (f(mid) > 0) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return (lo + hi) / 2;
  }

  double? _a0, _a1;

  /// Computes the pose of the source bottle.
  PourPose pose({
    required BottleShape shape,
    required Size size,
    required int capacity,
    required Offset home,
    required Offset liftedHome,
    required Offset lipTarget,
    required int dir,
  }) {
    final g = BottleGeometry.of(shape, size);
    final pivot = Offset(size.width / 2, size.height / 2);
    final lipLocal = dir > 0 ? g.lipRight : g.lipLeft;
    final v0 = LiquidSegment.total(srcBefore);
    _a0 ??= math.max(0.35, lipAngle(shape, size, capacity, v0) * 0.98);
    _a1 ??= math.max(
      _a0!,
      lipAngle(shape, size, capacity, math.max(0.0, v0 - amount)),
    );

    Offset originFor(double a) {
      final lipW = transformPoint(lipLocal, Offset.zero, a * dir, pivot);
      return lipTarget - lipW;
    }

    if (reducedMotion) {
      return PourPose(home, 0, home + lipLocal);
    }
    final tt = t;
    double angle;
    Offset origin;
    if (tt < phaseA) {
      final e = Curves.easeInOutCubic.transform(tt / phaseA);
      angle = _a0! * e;
      origin = Offset.lerp(liftedHome, originFor(_a0!), e)!;
    } else if (tt < phaseB) {
      final remaining = v0 - transferred;
      final a = lipAngle(shape, size, capacity, remaining);
      angle = a.clamp(_a0!, math.max(_a0!, _a1!));
      origin = originFor(angle);
    } else {
      final e = Curves.easeInOutCubic.transform((tt - phaseB) / (1 - phaseB));
      angle = _a1! * (1 - e);
      origin = Offset.lerp(originFor(_a1!), home, e)!;
    }
    final lip = transformPoint(lipLocal, origin, angle * dir, pivot);
    return PourPose(origin, angle * dir, lip);
  }
}
