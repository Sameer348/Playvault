import 'dart:math' as math;

import 'package:flutter/material.dart';

enum ParticleKind { droplet, confetti, sparkle }

/// A pooled particle. Mutable on purpose: particles are updated every frame
/// and reused, which avoids allocating thousands of objects.
class Particle {
  Offset pos = Offset.zero;
  Offset vel = Offset.zero;
  double life = 0; // seconds remaining
  double maxLife = 1;
  double size = 2;
  double rot = 0;
  double spin = 0;
  double gravity = 900;
  Color color = Colors.white;
  ParticleKind kind = ParticleKind.droplet;
  bool get alive => life > 0;
}

/// Fixed-capacity particle system (object pool).
class ParticleSystem {
  ParticleSystem({this.capacity = 600});

  final int capacity;
  final List<Particle> _pool = [];
  final math.Random _rng = math.Random();

  Iterable<Particle> get alive => _pool.where((p) => p.alive);
  bool get isActive => _pool.any((p) => p.alive);

  Particle? _obtain() {
    for (final p in _pool) {
      if (!p.alive) return p;
    }
    if (_pool.length < capacity) {
      final p = Particle();
      _pool.add(p);
      return p;
    }
    return null;
  }

  void update(double dt) {
    for (final p in _pool) {
      if (!p.alive) continue;
      p.life -= dt;
      p.vel = Offset(p.vel.dx * (1 - 1.2 * dt), p.vel.dy + p.gravity * dt);
      p.pos += p.vel * dt;
      p.rot += p.spin * dt;
    }
  }

  void clear() {
    for (final p in _pool) {
      p.life = 0;
    }
  }

  /// Tiny splash droplets where the stream hits the liquid.
  void splash(Offset at, Color color, {int count = 3}) {
    for (var i = 0; i < count; i++) {
      final p = _obtain();
      if (p == null) return;
      final a = -math.pi / 2 + (_rng.nextDouble() - 0.5) * 2.2;
      final s = 60 + _rng.nextDouble() * 110;
      p
        ..pos = at
        ..vel = Offset(math.cos(a) * s, math.sin(a) * s)
        ..maxLife = p.life = 0.25 + _rng.nextDouble() * 0.25
        ..size = 1.2 + _rng.nextDouble() * 1.8
        ..gravity = 700
        ..color = color
        ..kind = ParticleKind.droplet;
    }
  }

  /// Sparkle burst (bottle completed / colour revealed).
  void burst(
    Offset at,
    List<Color> colors, {
    int count = 18,
    double speed = 180,
  }) {
    for (var i = 0; i < count; i++) {
      final p = _obtain();
      if (p == null) return;
      final a = _rng.nextDouble() * math.pi * 2;
      final s = speed * (0.4 + _rng.nextDouble() * 0.6);
      p
        ..pos = at
        ..vel = Offset(math.cos(a) * s, math.sin(a) * s - 60)
        ..maxLife = p.life = 0.5 + _rng.nextDouble() * 0.5
        ..size = 1.5 + _rng.nextDouble() * 2.5
        ..gravity = 260
        ..rot = _rng.nextDouble() * math.pi
        ..spin = (_rng.nextDouble() - 0.5) * 8
        ..color = colors[_rng.nextInt(colors.length)]
        ..kind = ParticleKind.sparkle;
    }
  }

  /// Victory confetti raining from the top of [area].
  void confetti(Rect area, List<Color> colors, {int count = 140}) {
    for (var i = 0; i < count; i++) {
      final p = _obtain();
      if (p == null) return;
      p
        ..pos = Offset(
          area.left + _rng.nextDouble() * area.width,
          area.top - _rng.nextDouble() * area.height * 0.4,
        )
        ..vel = Offset(
          (_rng.nextDouble() - 0.5) * 120,
          80 + _rng.nextDouble() * 160,
        )
        ..maxLife = p.life = 2.2 + _rng.nextDouble() * 1.6
        ..size = 4 + _rng.nextDouble() * 5
        ..gravity = 120
        ..rot = _rng.nextDouble() * math.pi
        ..spin = (_rng.nextDouble() - 0.5) * 10
        ..color = colors[_rng.nextInt(colors.length)]
        ..kind = ParticleKind.confetti;
    }
  }
}

/// Draws a [ParticleSystem].
class ParticlePainter extends CustomPainter {
  ParticlePainter(this.system, {super.repaint});

  final ParticleSystem system;

  static void paintParticles(Canvas canvas, ParticleSystem system) {
    final paint = Paint();
    for (final p in system.alive) {
      final a = (p.life / p.maxLife).clamp(0.0, 1.0);
      paint.color = p.color.withValues(alpha: a);
      switch (p.kind) {
        case ParticleKind.droplet:
          canvas.drawCircle(p.pos, p.size, paint);
        case ParticleKind.sparkle:
          canvas.save();
          canvas.translate(p.pos.dx, p.pos.dy);
          canvas.rotate(p.rot);
          final s = p.size * (0.6 + a);
          final path = Path()
            ..moveTo(0, -s * 1.8)
            ..lineTo(s * 0.45, 0)
            ..lineTo(0, s * 1.8)
            ..lineTo(-s * 0.45, 0)
            ..close()
            ..moveTo(-s * 1.8, 0)
            ..lineTo(0, s * 0.45)
            ..lineTo(s * 1.8, 0)
            ..lineTo(0, -s * 0.45)
            ..close();
          canvas.drawPath(path, paint);
          canvas.restore();
        case ParticleKind.confetti:
          canvas.save();
          canvas.translate(p.pos.dx, p.pos.dy);
          canvas.rotate(p.rot);
          final squash = math.cos(p.rot * 1.7).abs() * 0.8 + 0.2;
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: Offset.zero,
                width: p.size,
                height: p.size * 0.55 * squash + 1,
              ),
              const Radius.circular(1.2),
            ),
            paint,
          );
          canvas.restore();
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) => paintParticles(canvas, system);

  @override
  bool shouldRepaint(covariant ParticlePainter oldDelegate) => true;
}
