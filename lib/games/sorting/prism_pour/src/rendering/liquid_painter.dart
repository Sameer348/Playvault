import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme/palette.dart';
import 'bottle_geometry.dart';
import 'bottle_visual.dart';

/// Result of laying out the liquid inside a (possibly tilted) bottle.
class LiquidLayout {
  LiquidLayout(this.poly, this.levels, this.minX, this.maxX, this.bottom);

  /// Inner cavity polygon in world space.
  final List<Offset> poly;

  /// levels[i] = world y of the top of segment i (surfaces stay horizontal).
  final List<double> levels;
  final double minX, maxX, bottom;

  double get surface => levels.isEmpty ? bottom : levels.last;
}

/// Draws the liquid bands. Liquid surfaces stay horizontal in world space
/// whatever the bottle's rotation, and each band's height is computed from
/// its *volume* (area) so tilting never creates or destroys liquid.
class LiquidPainter {
  const LiquidPainter._();

  static LiquidLayout layout(BottleVisual v) {
    final g = v.geometry;
    final poly = transformPoints(g.innerPolygon, v.origin, v.angle, v.pivot);
    var minX = double.infinity,
        maxX = -double.infinity,
        bottom = -double.infinity;
    for (final p in poly) {
      minX = math.min(minX, p.dx);
      maxX = math.max(maxX, p.dx);
      bottom = math.max(bottom, p.dy);
    }
    final unit = g.unitAreaFor(v.capacity);
    final levels = <double>[];
    var acc = 0.0;
    for (final s in v.segments) {
      acc += s.amount;
      levels.add(
        v.angle == 0 && acc >= v.capacity - 1e-6
            ? v.origin.dy + g.fillTop
            : levelForArea(poly, acc * unit),
      );
    }
    return LiquidLayout(poly, levels, minX, maxX, bottom);
  }

  static void paint(
    Canvas canvas,
    BottleVisual v,
    LiquidLayout lay,
    Path innerWorld,
  ) {
    if (v.segments.isEmpty) return;
    canvas.save();
    canvas.clipPath(innerWorld);
    final w = lay.maxX - lay.minX;
    var lower = lay.bottom + 2;
    for (var i = 0; i < v.segments.length; i++) {
      final seg = v.segments[i];
      final top = lay.levels[i];
      if (lower - top < 0.15) {
        lower = top;
        continue;
      }
      final base = _segmentColor(seg);
      final isTop = i == v.segments.length - 1;
      final rect = Rect.fromLTRB(
        lay.minX - 2,
        top - (isTop ? 0 : 0.6),
        lay.maxX + 2,
        lower,
      );
      final paint = Paint()
        ..shader = LinearGradient(
          colors: [
            LiquidPalette.shade(base),
            base,
            LiquidPalette.highlight(base),
            base,
            LiquidPalette.shade(base),
          ],
          stops: const [0.0, 0.22, 0.42, 0.7, 1.0],
        ).createShader(Rect.fromLTWH(lay.minX, top, w, 1));
      if (isTop && v.wobble > 0.05) {
        canvas.drawPath(_wobblyTop(rect, v), paint);
      } else {
        canvas.drawRect(rect, paint);
      }
      // Soft vertical depth: slightly darker toward the bottom of the band.
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.white.withValues(alpha: 0.10),
              Colors.black.withValues(alpha: 0.10),
            ],
          ).createShader(rect),
      );
      // Thin separator between different colours for crisp layers.
      if (!isTop) {
        canvas.drawLine(
          Offset(lay.minX, top),
          Offset(lay.maxX, top),
          Paint()
            ..color = Colors.white.withValues(alpha: 0.16)
            ..strokeWidth = 0.8,
        );
      }
      if (seg.hidden || seg.reveal < 1) _paintHiddenMark(canvas, v, rect, seg);
      if (v.symbols && !seg.hidden && v.angle.abs() < 0.05) {
        _paintSymbols(canvas, v, rect, seg);
      }
      lower = top;
    }
    canvas.restore();
  }

  static Color _segmentColor(LiquidSegment s) {
    final c = LiquidPalette.of(s.color);
    if (!s.hidden && s.reveal >= 1) return c;
    final t = s.hidden ? 0.0 : s.reveal;
    return Color.lerp(LiquidPalette.hidden, c, Curves.easeOut.transform(t))!;
  }

  static Path _wobblyTop(Rect r, BottleVisual v) {
    final p = Path()..moveTo(r.left, r.bottom);
    const steps = 16;
    for (var i = 0; i <= steps; i++) {
      final x = r.left + r.width * i / steps;
      final y =
          r.top + math.sin(i / steps * math.pi * 2 + v.time * 14) * v.wobble;
      p.lineTo(x, y);
    }
    p.lineTo(r.right, r.bottom);
    p.close();
    return p;
  }

  static final Map<String, TextPainter> _glyphs = {};

  static TextPainter _glyph(String s, double size, Color color) {
    final key = '$s|${size.round()}|${color.toARGB32()}';
    return _glyphs.putIfAbsent(key, () {
      if (_glyphs.length > 200) _glyphs.clear();
      return TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(
            fontSize: size,
            color: color,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
    });
  }

  static void _paintHiddenMark(
    Canvas c,
    BottleVisual v,
    Rect band,
    LiquidSegment s,
  ) {
    final alpha = s.hidden ? 1.0 : (1 - s.reveal).clamp(0.0, 1.0);
    if (alpha <= 0 || v.angle.abs() > 0.05) return;
    // Diagonal sheen stripes to suggest "mystery".
    final stripe = Paint()
      ..color = Colors.white.withValues(alpha: 0.05 * alpha)
      ..strokeWidth = 3;
    for (var x = band.left - band.height; x < band.right; x += 8) {
      c.drawLine(
        Offset(x, band.bottom),
        Offset(x + band.height, band.top),
        stripe,
      );
    }
    final unitH = band.height / math.max(1, s.amount);
    final tp = _glyph(
      '?',
      math.min(unitH * 0.62, v.size.width * 0.42),
      Colors.white.withValues(alpha: 0.75 * alpha),
    );
    for (var i = 0; i < s.amount.round(); i++) {
      final cy = band.bottom - unitH * (i + 0.5);
      tp.paint(c, Offset(band.center.dx - tp.width / 2, cy - tp.height / 2));
    }
  }

  static void _paintSymbols(
    Canvas c,
    BottleVisual v,
    Rect band,
    LiquidSegment s,
  ) {
    final n = s.amount.round();
    if (n <= 0) return;
    final unitH = band.height / s.amount;
    final tp = _glyph(
      LiquidPalette.symbols[s.color % LiquidPalette.symbols.length],
      math.min(unitH * 0.5, v.size.width * 0.32),
      Colors.black.withValues(alpha: 0.45),
    );
    for (var i = 0; i < n; i++) {
      final cy = band.bottom - unitH * (i + 0.5);
      tp.paint(c, Offset(band.center.dx - tp.width / 2, cy - tp.height / 2));
    }
  }
}

/// Glossy meniscus highlight on the top liquid surface.
class LiquidSurfacePainter {
  const LiquidSurfacePainter._();

  static void paint(
    Canvas canvas,
    BottleVisual v,
    LiquidLayout lay,
    Path innerWorld,
  ) {
    if (v.segments.isEmpty || LiquidSegment.total(v.segments) < 0.05) return;
    final top = lay.surface;
    final color = LiquidPalette.of(v.segments.last.color);
    canvas.save();
    canvas.clipPath(innerWorld);
    final h = math.max(2.0, v.size.width * 0.09);
    final r = Rect.fromLTRB(lay.minX, top - h * 0.5, lay.maxX, top + h * 0.5);
    canvas.drawOval(
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(
              alpha: v.segments.last.hidden ? 0.15 : 0.55,
            ),
            LiquidPalette.highlight(color).withValues(alpha: 0.0),
          ],
        ).createShader(r),
    );
    canvas.drawLine(
      Offset(lay.minX, top),
      Offset(lay.maxX, top),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.35)
        ..strokeWidth = 1.0,
    );
    canvas.restore();
  }
}

/// Small rising bubbles inside the liquid (after a pour, when settling).
class BubblePainter {
  const BubblePainter._();

  static void paint(
    Canvas canvas,
    BottleVisual v,
    LiquidLayout lay,
    Path innerWorld,
  ) {
    if (v.bubbles.isEmpty || v.angle.abs() > 0.2) return;
    final g = v.geometry;
    canvas.save();
    canvas.clipPath(innerWorld);
    final fill = Paint()..color = Colors.white.withValues(alpha: 0.35);
    final ring = Paint()
      ..color = Colors.white.withValues(alpha: 0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7;
    final bodyW = g.size.width - g.thickness * 2;
    for (final b in v.bubbles) {
      final p = v.origin + Offset(g.thickness + b.x * bodyW, b.y);
      if (p.dy < lay.surface + b.r) continue; // bubbles pop at the surface
      canvas.drawCircle(p, b.r, fill);
      canvas.drawCircle(p, b.r, ring);
    }
    canvas.restore();
  }
}
