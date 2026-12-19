import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import '../game/models/bottle.dart';
import 'bottle_geometry.dart';

/// A contiguous band of liquid of one colour (amount in units, may be
/// fractional while a pour is in progress).
class LiquidSegment {
  const LiquidSegment(
    this.color,
    this.amount, {
    this.hidden = false,
    this.reveal = 1,
  });

  final int color;
  final double amount;
  final bool hidden;

  /// 0 = still showing the hidden look, 1 = fully revealed. Only meaningful
  /// for layers that are in the middle of a reveal animation.
  final double reveal;

  LiquidSegment withAmount(double a) =>
      LiquidSegment(color, a, hidden: hidden, reveal: reveal);

  /// Converts bottle layers into merged segments (same visible colour merges).
  static List<LiquidSegment> fromBottle(Bottle b) {
    final out = <LiquidSegment>[];
    for (final l in b.layers) {
      if (out.isNotEmpty &&
          !l.hidden &&
          !out.last.hidden &&
          out.last.color == l.color) {
        out[out.length - 1] = out.last.withAmount(out.last.amount + 1);
      } else {
        out.add(LiquidSegment(l.color, 1, hidden: l.hidden));
      }
    }
    return out;
  }

  static double total(List<LiquidSegment> s) =>
      s.fold(0.0, (a, b) => a + b.amount);
}

/// A rising bubble, in local upright bottle coordinates.
class Bubble {
  Bubble(this.x, this.y, this.r, this.speed);
  double x; // 0..1 across the body width
  double y; // local px
  final double r;
  final double speed;
}

/// Everything a painter needs to draw one bottle in one frame.
class BottleVisual {
  BottleVisual({
    required this.shape,
    required this.size,
    required this.origin,
    required this.capacity,
    required this.segments,
    this.angle = 0,
    this.tint,
    this.lift = 0,
    this.selected = false,
    this.hint = 0,
    this.complete = false,
    this.cork = 0,
    this.wobble = 0,
    this.time = 0,
    this.bubbles = const [],
    this.homeBase,
    this.symbols = false,
    this.dim = 0,
  });

  final BottleShape shape;
  final Size size;

  /// World position of the top-left of the (unrotated) bottle box.
  final Offset origin;
  final int capacity;
  final List<LiquidSegment> segments;

  /// Rotation in radians around [pivot] (positive = clockwise).
  final double angle;
  final int? tint;
  final double lift;
  final bool selected;

  /// 0..1 pulsing hint highlight.
  final double hint;
  final bool complete;

  /// 0..1 cork drop animation.
  final double cork;

  /// Surface wobble amplitude in px.
  final double wobble;
  final double time;
  final List<Bubble> bubbles;

  /// World point of the bottle's resting base, for the ground shadow.
  final Offset? homeBase;
  final bool symbols;

  /// 0..1 – dims bottles that are not part of the current hint.
  final double dim;

  BottleGeometry get geometry => BottleGeometry.of(shape, size);

  /// Rotation pivot in local coordinates (the bottle's centre).
  Offset get pivot => Offset(size.width / 2, size.height * 0.5);

  Float64List get matrix {
    final c = math.cos(angle), s = math.sin(angle);
    final px = pivot.dx, py = pivot.dy;
    final tx = origin.dx + px - (px * c - py * s);
    final ty = origin.dy + py - (px * s + py * c);
    // Column-major 4x4.
    return Float64List.fromList([
      c, s, 0, 0, //
      -s, c, 0, 0, //
      0, 0, 1, 0, //
      tx, ty, 0, 1,
    ]);
  }

  Offset toWorld(Offset local) => transformPoint(local, origin, angle, pivot);
}
