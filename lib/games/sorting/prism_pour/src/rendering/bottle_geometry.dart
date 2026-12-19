import 'dart:math' as math;
import 'dart:ui';

import '../game/models/bottle.dart';

/// Geometry of one bottle at a given size, in *local* coordinates
/// (origin = top-left of the bottle box, y down). Built from a half-width
/// profile function so the outer glass, the inner cavity and the polygon
/// used for volume maths always agree.
///
/// Instances are cached per (shape, size) – see [BottleGeometry.of].
class BottleGeometry {
  BottleGeometry._(this.shape, this.size) {
    final w = size.width, h = size.height;
    thickness = math.max(2.0, w * 0.05);
    final cx = w / 2;

    const samples = 56;
    final outerL = <Offset>[], outerR = <Offset>[];
    final innerL = <Offset>[], innerR = <Offset>[];
    for (var i = 0; i <= samples; i++) {
      final t = i / samples;
      final y = t * h;
      final hw = _profile(shape, t) * w / 2;
      outerL.add(Offset(cx - hw, y));
      outerR.add(Offset(cx + hw, y));
      final iy = math.min(y, h - thickness);
      final ihw = math.max(0.0, hw - thickness);
      innerL.add(Offset(cx - ihw, iy + (i == 0 ? thickness * 0.4 : 0)));
      innerR.add(Offset(cx + ihw, iy + (i == 0 ? thickness * 0.4 : 0)));
    }
    outer = _smoothClosed(outerL, outerR);
    innerPolygon = [...innerL, ...innerR.reversed];
    inner = _smoothClosed(innerL, innerR);

    final rimHw = _profile(shape, 0) * w / 2;
    lipLeft = Offset(cx - rimHw, 0);
    lipRight = Offset(cx + rimHw, 0);
    mouth = Offset(cx, 0);
    fillTop = _fillTop(shape) * h;
    neckBottom = _neckBottom(shape) * h;
    // Liquid starts to flow once it reaches roughly the middle of the neck;
    // the stream itself leaves from the lip. Keeps tilt angles natural.
    pourPointRight = Offset(lipRight.dx - thickness, neckBottom * 0.55);
    final full = polygonAreaBelow(innerPolygon, fillTop);
    unitAreaFor = (int capacity) => full / capacity;
    bodyRect = Rect.fromLTRB(cx - w / 2, neckBottom, cx + w / 2, h);
  }

  static final Map<(BottleShape, int, int), BottleGeometry> _cache = {};

  static BottleGeometry of(BottleShape shape, Size size) {
    final key = (shape, (size.width * 4).round(), (size.height * 4).round());
    if (_cache.length > 64) _cache.clear();
    return _cache.putIfAbsent(key, () => BottleGeometry._(shape, size));
  }

  /// Height / width ratio used for layout.
  static double aspect(BottleShape s) => switch (s) {
    BottleShape.classic => 3.0,
    BottleShape.flask => 2.55,
    BottleShape.cylinder => 3.6,
    BottleShape.vial => 2.6,
  };

  /// Vials are drawn smaller than regular bottles.
  static double scale(BottleShape s) => s == BottleShape.vial ? 0.62 : 1.0;

  final BottleShape shape;
  final Size size;
  late final double thickness;
  late final Path outer;
  late final Path inner;
  late final List<Offset> innerPolygon;
  late final Offset lipLeft, lipRight, mouth;

  /// Highest liquid level (local y) when upright and full.
  late final double fillTop;
  late final double neckBottom;

  /// Point the liquid must reach (when tilted right) before it pours.
  late final Offset pourPointRight;
  late final double Function(int capacity) unitAreaFor;
  late final Rect bodyRect;

  // ---- profiles: half-width (0..1 of w/2) as a function of t = y/h --------

  static double _smooth(double a, double b, double t) {
    final x = ((t - a) / (b - a)).clamp(0.0, 1.0);
    return x * x * (3 - 2 * x);
  }

  static double _roundBottom(double t, double start, double base) {
    final u = ((t - start) / (1 - start)).clamp(0.0, 1.0);
    return base + (1 - base) * math.sqrt(math.max(0, 1 - u * u));
  }

  static double _profile(BottleShape s, double t) {
    switch (s) {
      case BottleShape.classic:
        if (t < 0.045) return 0.64;
        if (t < 0.15) return 0.55;
        if (t < 0.30) return 0.55 + 0.45 * _smooth(0.15, 0.30, t);
        if (t < 0.86) return 1.0;
        return _roundBottom(t, 0.86, 0.42);
      case BottleShape.flask:
        if (t < 0.045) return 0.56;
        if (t < 0.30) return 0.46;
        // Bulb: super-ellipse centred low in the bottle.
        final u = ((t - 0.66) / 0.34).abs().clamp(0.0, 1.0);
        final bulb = math.pow(1 - math.pow(u, 2.6), 1 / 2.6).toDouble();
        final v = math.max(0.46, bulb);
        return t > 0.97 ? v * (1 - (t - 0.97) * 6) : v;
      case BottleShape.cylinder:
        if (t < 0.035) return 0.66;
        if (t < 0.09) return 0.58;
        if (t < 0.17) return 0.58 + 0.42 * _smooth(0.09, 0.17, t);
        if (t < 0.9) return 1.0;
        return _roundBottom(t, 0.9, 0.45);
      case BottleShape.vial:
        if (t < 0.05) return 0.86;
        if (t < 0.76) return 0.74;
        return 0.74 * _roundBottom(t, 0.76, 0.0);
    }
  }

  static double _fillTop(BottleShape s) => switch (s) {
    BottleShape.classic => 0.235,
    BottleShape.flask => 0.40,
    BottleShape.cylinder => 0.14,
    BottleShape.vial => 0.15,
  };

  static double _neckBottom(BottleShape s) => switch (s) {
    BottleShape.classic => 0.24,
    BottleShape.flask => 0.42,
    BottleShape.cylinder => 0.14,
    BottleShape.vial => 0.06,
  };

  /// Closed smooth path through the left edge (top→bottom) and right edge
  /// (bottom→top), using quadratic midpoint smoothing.
  static Path _smoothClosed(List<Offset> left, List<Offset> right) {
    final pts = [...left, ...right.reversed];
    final p = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length - 1; i++) {
      final mid = Offset(
        (pts[i].dx + pts[i + 1].dx) / 2,
        (pts[i].dy + pts[i + 1].dy) / 2,
      );
      p.quadraticBezierTo(pts[i].dx, pts[i].dy, mid.dx, mid.dy);
    }
    p.lineTo(pts.last.dx, pts.last.dy);
    p.close();
    return p;
  }
}

// ---- polygon maths ---------------------------------------------------------

/// Area of the part of [poly] with y ≥ [level] (i.e. below a horizontal
/// line, since y grows downwards). Sutherland–Hodgman clip + shoelace.
double polygonAreaBelow(List<Offset> poly, double level) {
  final clipped = <Offset>[];
  for (var i = 0; i < poly.length; i++) {
    final a = poly[i];
    final b = poly[(i + 1) % poly.length];
    final ina = a.dy >= level, inb = b.dy >= level;
    if (ina) clipped.add(a);
    if (ina != inb) {
      final t = (level - a.dy) / (b.dy - a.dy);
      clipped.add(Offset(a.dx + (b.dx - a.dx) * t, level));
    }
  }
  return _area(clipped);
}

double _area(List<Offset> p) {
  if (p.length < 3) return 0;
  var s = 0.0;
  for (var i = 0; i < p.length; i++) {
    final a = p[i], b = p[(i + 1) % p.length];
    s += a.dx * b.dy - b.dx * a.dy;
  }
  return s.abs() / 2;
}

/// Finds the world-space y of a horizontal liquid surface such that the area
/// of [poly] below it equals [area]. Binary search; poly is in world space.
double levelForArea(List<Offset> poly, double area) {
  var lo = double.infinity, hi = -double.infinity;
  for (final p in poly) {
    if (p.dy < lo) lo = p.dy;
    if (p.dy > hi) hi = p.dy;
  }
  if (area <= 0) return hi;
  // lo = top-most (smallest y) → max area; hi = bottom-most → zero area.
  var top = lo, bottom = hi;
  for (var i = 0; i < 22; i++) {
    final mid = (top + bottom) / 2;
    if (polygonAreaBelow(poly, mid) > area) {
      top = mid;
    } else {
      bottom = mid;
    }
  }
  return (top + bottom) / 2;
}

/// Rotates/translates local points into world space.
List<Offset> transformPoints(
  List<Offset> pts,
  Offset origin,
  double angle,
  Offset pivot,
) {
  final c = math.cos(angle), s = math.sin(angle);
  return [
    for (final p in pts)
      Offset(
        origin.dx + pivot.dx + (p.dx - pivot.dx) * c - (p.dy - pivot.dy) * s,
        origin.dy + pivot.dy + (p.dx - pivot.dx) * s + (p.dy - pivot.dy) * c,
      ),
  ];
}

Offset transformPoint(Offset p, Offset origin, double angle, Offset pivot) =>
    transformPoints([p], origin, angle, pivot).first;
