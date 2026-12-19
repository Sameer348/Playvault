import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme/palette.dart';
import 'bottle_visual.dart';
import 'glass_effects.dart';
import 'liquid_painter.dart';
import 'particles.dart';

/// Composes all bottle layers in the right order:
/// shadow → glass back → liquid → surface → bubbles → glass front → cork → glow.
class BottleRenderer {
  const BottleRenderer._();

  static void paint(Canvas canvas, BottleVisual v) {
    BottleShadowPainter.paint(canvas, v);

    final g = v.geometry;
    final innerWorld = g.inner.transform(v.matrix);
    final lay = LiquidPainter.layout(v);

    canvas.save();
    canvas.transform(v.matrix);
    GlassReflectionPainter.paintBack(canvas, v);
    canvas.restore();

    LiquidPainter.paint(canvas, v, lay, innerWorld);
    LiquidSurfacePainter.paint(canvas, v, lay, innerWorld);
    BubblePainter.paint(canvas, v, lay, innerWorld);

    canvas.save();
    canvas.transform(v.matrix);
    GlassReflectionPainter.paintFront(canvas, v);
    GlassReflectionPainter.paintCork(canvas, v);
    GlassReflectionPainter.paintGlow(canvas, v);
    if (v.dim > 0) {
      canvas.drawPath(
        g.outer,
        Paint()..color = Colors.black.withValues(alpha: 0.35 * v.dim),
      );
    }
    canvas.restore();
  }
}

/// A falling stream of liquid between two bottles.
class PourStream {
  const PourStream({
    required this.from,
    required this.to,
    required this.color,
    required this.width,
    required this.progress,
    required this.time,
  });

  final Offset from;
  final Offset to;
  final int color;
  final double width;

  /// 0..1 – how much of the stream has "fallen" (head of the stream).
  final double progress;
  final double time;

  void paint(Canvas canvas) {
    if (progress <= 0) return;
    final c = LiquidPalette.of(color);
    final head = Offset.lerp(from, to, progress.clamp(0.0, 1.0))!;
    final dx = to.dx - from.dx;
    final ctrl = Offset(
      from.dx + dx * 0.15,
      from.dy + (head.dy - from.dy) * 0.1,
    );
    final path = Path()
      ..moveTo(from.dx, from.dy)
      ..quadraticBezierTo(ctrl.dx, ctrl.dy, head.dx, head.dy);
    // Slight width shimmer makes the stream feel alive.
    final w = width * (0.9 + 0.1 * math.sin(time * 40));
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = w
        ..color = c,
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = w * 0.3
        ..color = LiquidPalette.highlight(c).withValues(alpha: 0.8),
    );
  }
}

/// Paints the whole board in a single pass: bottles, streams, particles.
/// Using one painter keeps compositing cheap and lets the pouring bottle be
/// drawn on top of everything else.
class BoardPainter extends CustomPainter {
  BoardPainter({
    required this.visuals,
    required this.streams,
    required this.particles,
    required this.frontIndices,
    super.repaint,
  });

  final List<BottleVisual> Function() visuals;
  final List<PourStream> Function() streams;
  final ParticleSystem particles;

  /// Bottles to paint last (currently pouring), so they overlap others.
  final Set<int> Function() frontIndices;

  @override
  void paint(Canvas canvas, Size size) {
    final vs = visuals();
    final front = frontIndices();
    for (var i = 0; i < vs.length; i++) {
      if (!front.contains(i)) BottleRenderer.paint(canvas, vs[i]);
    }
    for (final s in streams()) {
      s.paint(canvas);
    }
    for (final i in front) {
      if (i < vs.length) BottleRenderer.paint(canvas, vs[i]);
    }
    ParticlePainter.paintParticles(canvas, particles);
  }

  @override
  bool shouldRepaint(covariant BoardPainter oldDelegate) => true;
}

/// A single static decorative bottle (home screen, splash, icon rendering).
class BottlePainter extends CustomPainter {
  BottlePainter(this.visual);
  final BottleVisual visual;

  @override
  void paint(Canvas canvas, Size size) => BottleRenderer.paint(canvas, visual);

  @override
  bool shouldRepaint(covariant BottlePainter old) => old.visual != visual;
}
