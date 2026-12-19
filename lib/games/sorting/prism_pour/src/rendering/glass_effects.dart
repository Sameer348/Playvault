import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/palette.dart';
import 'bottle_visual.dart';

/// Soft elliptical contact shadow on the "table" under a bottle.
class BottleShadowPainter {
  const BottleShadowPainter._();

  static void paint(Canvas canvas, BottleVisual v) {
    final base = v.homeBase;
    if (base == null) return;
    // Fade/shrink as the bottle moves away from its resting place.
    final away =
        (v.origin.dy + v.size.height - base.dy).abs() +
        (v.origin.dx + v.size.width / 2 - base.dx).abs() * 0.6;
    final k = (1 - away / (v.size.height * 0.9)).clamp(0.0, 1.0);
    if (k <= 0.02) return;
    final w = v.size.width * (0.75 + 0.35 * k);
    final h = v.size.width * 0.2;
    final center = base + Offset(0, v.size.width * 0.05);
    // Radial gradients are circular, so squash a circle into an ellipse.
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(1, h / w);
    final r = Rect.fromCircle(center: Offset.zero, radius: w / 2);
    canvas.drawCircle(
      Offset.zero,
      w / 2,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.black.withValues(alpha: 0.42 * k),
            Colors.black.withValues(alpha: 0.18 * k),
            Colors.black.withValues(alpha: 0.0),
          ],
          stops: const [0, 0.55, 1],
        ).createShader(r),
    );
    canvas.restore();
  }
}

/// The glass itself: thickness, back face, reflections, rim and outline.
/// Painted in the bottle's local (rotated) coordinate frame.
class GlassReflectionPainter {
  const GlassReflectionPainter._();

  /// Back face of the glass, drawn *before* the liquid.
  static void paintBack(Canvas canvas, BottleVisual v) {
    final g = v.geometry;
    final w = v.size.width, h = v.size.height;
    final bounds = Offset.zero & v.size;
    // Glass body: edges more opaque than the centre → reads as thickness.
    canvas.drawPath(
      g.outer,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.white.withValues(alpha: 0.20),
            Colors.white.withValues(alpha: 0.05),
            Colors.white.withValues(alpha: 0.03),
            Colors.white.withValues(alpha: 0.07),
            Colors.white.withValues(alpha: 0.22),
          ],
          stops: const [0, 0.18, 0.5, 0.82, 1],
        ).createShader(bounds),
    );
    if (v.tint != null) {
      canvas.drawPath(
        g.inner,
        Paint()..color = LiquidPalette.of(v.tint!).withValues(alpha: 0.12),
      );
    }
    // Inner shadow at the bottom of the cavity.
    canvas.drawPath(
      g.inner,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black.withValues(alpha: 0.18)],
          stops: const [0.75, 1],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );
  }

  /// Highlights, rim and outline, drawn *after* the liquid.
  static void paintFront(Canvas canvas, BottleVisual v) {
    final g = v.geometry;
    final w = v.size.width, h = v.size.height;

    // Main vertical highlight streak (left side of the body).
    final streak = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        w * 0.17,
        g.neckBottom + h * 0.05,
        w * 0.11,
        (h - g.neckBottom) * 0.72,
      ),
      Radius.circular(w * 0.06),
    );
    canvas.save();
    canvas.clipPath(g.outer);
    canvas.drawRRect(
      streak,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.0),
            Colors.white.withValues(alpha: 0.55),
            Colors.white.withValues(alpha: 0.22),
            Colors.white.withValues(alpha: 0.0),
          ],
          stops: const [0, 0.18, 0.7, 1],
        ).createShader(streak.outerRect),
    );
    // Thin secondary streak on the right (refraction-like).
    final streak2 = Rect.fromLTWH(
      w * 0.74,
      g.neckBottom + h * 0.1,
      w * 0.04,
      (h - g.neckBottom) * 0.55,
    );
    canvas.drawRect(
      streak2,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: 0.28),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(streak2),
    );
    // Shoulder gloss spot.
    final spot = Rect.fromCenter(
      center: Offset(w * 0.33, g.neckBottom + h * 0.015),
      width: w * 0.28,
      height: h * 0.04,
    );
    canvas.drawOval(
      spot,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: 0.5),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(spot),
    );
    // Bottom caustic glow.
    final caustic = Rect.fromCenter(
      center: Offset(w * 0.5, h - g.thickness * 2.2),
      width: w * 0.6,
      height: h * 0.035,
    );
    canvas.drawOval(
      caustic,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: 0.30),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(caustic),
    );
    canvas.restore();

    // Tinted bottles: coloured band on the neck + droplet badge.
    if (v.tint != null) {
      final c = LiquidPalette.of(v.tint!);
      final band = RRect.fromRectAndRadius(
        Rect.fromLTRB(
          g.lipLeft.dx - 1,
          h * 0.06,
          g.lipRight.dx + 1,
          h * 0.06 + math.max(4, h * 0.035),
        ),
        const Radius.circular(3),
      );
      canvas.drawRRect(band, Paint()..color = c);
      canvas.drawRRect(
        band,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8,
      );
    }

    // Outline with a light-to-dark gradient for the glass edge.
    canvas.drawPath(
      g.outer,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.2, w * 0.022)
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.85),
            Colors.white.withValues(alpha: 0.35),
            Colors.white.withValues(alpha: 0.6),
          ],
        ).createShader(Offset.zero & v.size),
    );
    // Inner edge line (glass thickness).
    canvas.drawPath(
      g.inner,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7
        ..color = Colors.white.withValues(alpha: 0.18),
    );
    // Rim lip.
    final rim = RRect.fromRectAndRadius(
      Rect.fromLTRB(
        g.lipLeft.dx - w * 0.02,
        -h * 0.004,
        g.lipRight.dx + w * 0.02,
        h * 0.035,
      ),
      Radius.circular(w * 0.05),
    );
    canvas.drawRRect(
      rim,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.white.withValues(alpha: 0.75),
            Colors.white.withValues(alpha: 0.35),
            Colors.white.withValues(alpha: 0.7),
          ],
        ).createShader(rim.outerRect),
    );
  }

  /// Selection / hint halo around the outline.
  static void paintGlow(Canvas canvas, BottleVisual v) {
    final g = v.geometry;
    if (v.selected) {
      for (final (width, alpha) in [(9.0, 0.10), (5.0, 0.22), (2.2, 0.75)]) {
        canvas.drawPath(
          g.outer,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = width
            ..color = AppColors.accent.withValues(alpha: alpha),
        );
      }
    }
    if (v.hint > 0) {
      final a = v.hint;
      for (final (width, alpha) in [(12.0, 0.12), (6.0, 0.25), (2.5, 0.9)]) {
        canvas.drawPath(
          g.outer,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = width
            ..color = AppColors.gold.withValues(alpha: alpha * a),
        );
      }
    }
  }

  /// Cork that drops into a completed bottle.
  static void paintCork(Canvas canvas, BottleVisual v) {
    if (!v.complete || v.cork <= 0) return;
    final g = v.geometry;
    final w = v.size.width, h = v.size.height;
    final t = Curves.easeOutBack.transform(v.cork.clamp(0.0, 1.0));
    final cw = (g.lipRight.dx - g.lipLeft.dx) * 0.92;
    final ch = h * 0.075;
    final y = -ch * 0.55 - (1 - t) * h * 0.25;
    final r = RRect.fromRectAndRadius(
      Rect.fromLTWH(w / 2 - cw / 2, y, cw, ch),
      Radius.circular(cw * 0.22),
    );
    canvas.drawRRect(
      r,
      Paint()
        ..color = Color.fromRGBO(255, 255, 255, v.cork.clamp(0, 1).toDouble())
        ..shader = const LinearGradient(
          colors: [Color(0xFF8A5A33), Color(0xFFD9A066), Color(0xFF9B6A3D)],
          stops: [0, 0.4, 1],
        ).createShader(r.outerRect),
    );
    canvas.drawLine(
      Offset(r.left + cw * 0.2, r.top + ch * 0.3),
      Offset(r.right - cw * 0.2, r.top + ch * 0.3),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.4)
        ..strokeWidth = 1,
    );
  }
}
