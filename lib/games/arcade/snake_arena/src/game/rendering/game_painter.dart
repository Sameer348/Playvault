import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import '../../models/game_settings.dart';
import '../camera/game_camera.dart';
import '../engine/game_world.dart';
import '../entities/snake.dart';
import 'arena_renderer.dart';
import 'sprite_atlas.dart';

/// Renders one frame of the world. Repaints are driven by [repaint]
/// (the game loop), so the widget tree never rebuilds per frame.
class GamePainter extends CustomPainter {
  GamePainter({
    required this.world,
    required this.camera,
    required this.atlas,
    required this.arena,
    required this.quality,
    required super.repaint,
  });

  final GameWorld world;
  final GameCamera camera;
  final SpriteAtlas atlas;
  final ArenaRenderer arena;
  final GraphicsQuality quality;

  final AtlasBatch _batch = AtlasBatch();
  final Paint _atlasPaint = Paint()..filterQuality = FilterQuality.low;
  final Paint _additive = Paint()
    ..blendMode = BlendMode.plus
    ..filterQuality = FilterQuality.low;
  final Paint _eyeWhite = Paint()..color = const Color(0xFFFFFFFF);
  final Paint _pupil = Paint();
  final Map<int, TextPainter> _labels = {};

  /// Font for rival name labels; null = platform default. (The screenshot
  /// tool sets this because tests have no system font.)
  static String? labelFontFamily;

  @override
  void paint(Canvas canvas, Size size) {
    final t = world.time;
    final s = camera.scale;
    canvas.save();
    canvas.translate(
      size.width / 2 + camera.shakeX,
      size.height / 2 + camera.shakeY,
    );
    canvas.scale(s);
    canvas.translate(-camera.x, -camera.y);

    final view = Rect.fromCenter(
      center: Offset(camera.x, camera.y),
      width: camera.viewW + 120,
      height: camera.viewH + 120,
    );
    final high = quality == GraphicsQuality.high;
    final lowQ = quality == GraphicsQuality.low;

    arena.paintFloor(canvas, world.arenaRadius, view);
    arena.paintGrid(canvas, view, s);
    if (!lowQ) {
      arena.paintDecor(
        canvas,
        view,
        t,
        world.arenaRadius,
        _batch,
        atlas,
        _additive,
      );
    }

    _paintFood(canvas, view, t, lowQ);

    // AIs first, the player on top.
    for (final snake in world.snakes) {
      if (snake.alive && !snake.isPlayer) {
        _paintSnake(canvas, snake, view, t, high, lowQ);
      }
    }
    if (world.player.alive) {
      _paintSnake(canvas, world.player, view, t, high, lowQ);
    }

    _paintParticles(canvas, view);
    arena.paintBorder(canvas, world.arenaRadius, t, !lowQ);
    canvas.restore();
  }

  void _paintFood(Canvas canvas, Rect view, double t, bool lowQ) {
    final f = world.food;
    final l = view.left, r = view.right, tp = view.top, b = view.bottom;
    if (!lowQ) {
      for (var i = 0; i < f.count; i++) {
        final x = f.x[i], y = f.y[i];
        if (x < l || x > r || y < tp || y > b) continue;
        final pulse = 0.75 + 0.25 * math.sin(t * 3 + f.phase[i]);
        final pop = f.age[i] < 0.25 ? f.age[i] * 4 : 1.0;
        _batch.add(
          SpriteAtlas.glow,
          x,
          y,
          f.radius[i] * 5.2 * pulse * pop,
          (f.color[i] & 0x00FFFFFF) | 0x99000000,
        );
      }
      _batch.flush(canvas, atlas, _additive);
    }
    for (var i = 0; i < f.count; i++) {
      final x = f.x[i], y0 = f.y[i];
      if (x < l || x > r || y0 < tp || y0 > b) continue;
      final y = y0 + math.sin(t * 2.2 + f.phase[i]) * 1.6;
      final pop = f.age[i] < 0.25 ? f.age[i] * 4 : 1.0;
      _batch.add(
        SpriteAtlas.orb,
        x,
        y,
        f.radius[i] * 2.6 * pop,
        f.color[i] | 0xFF000000,
      );
    }
    _batch.flush(canvas, atlas, _atlasPaint);
  }

  void _paintSnake(
    Canvas canvas,
    Snake sn,
    Rect view,
    double t,
    bool high,
    bool lowQ,
  ) {
    final r = sn.radius;
    final n = sn.count;
    // Cull snakes whose head and tail are both far outside the view.
    final margin = r * 2 + n * sn.spacing;
    if (sn.headX < view.left - margin ||
        sn.headX > view.right + margin ||
        sn.headY < view.top - margin ||
        sn.headY > view.bottom + margin) {
      return;
    }
    final shielded = sn.shield > 0;
    final alpha = shielded ? (0.45 + 0.35 * math.sin(t * 18).abs()) : 1.0;
    final a8 = (alpha * 255).round() << 24;
    final l = view.left - r,
        rt = view.right + r,
        tp = view.top - r,
        b = view.bottom + r;

    // Glow while boosting (and always a faint aura for the player).
    if (!lowQ && (sn.boosting || (high && sn.isPlayer))) {
      final g = sn.skin.glowColor.toARGB32() & 0x00FFFFFF;
      final ga = sn.boosting ? 0x88000000 : 0x26000000;
      for (var i = n - 1; i >= 0; i -= 2) {
        final x = sn.xs[i], y = sn.ys[i];
        if (x < l || x > rt || y < tp || y > b) continue;
        _batch.add(SpriteAtlas.glow, x, y, r * 4.2, g | ga);
      }
      _batch.flush(canvas, atlas, _additive);
    }

    // Dark outline pass for definition against any arena.
    if (!lowQ) {
      final shadow = shielded ? 0x33000000 : 0x8C000000;
      for (var i = n - 1; i >= 0; i--) {
        final x = sn.xs[i], y = sn.ys[i];
        if (x < l || x > rt || y < tp || y > b) continue;
        _batch.add(
          SpriteAtlas.ball,
          x + r * 0.08,
          y + r * 0.14,
          r * 2.3,
          shadow,
        );
      }
      _batch.flush(canvas, atlas, _atlasPaint);
    }

    // Body, tail to head. The tail tapers slightly.
    final skin = sn.skin;
    for (var i = n - 1; i >= 0; i--) {
      final x = sn.xs[i], y = sn.ys[i];
      if (x < l || x > rt || y < tp || y > b) continue;
      final taper = i > n - 6 ? 0.72 + 0.28 * (n - 1 - i) / 5 : 1.0;
      final head = i == 0 ? 1.12 : 1.0;
      final c = skin.segmentColor(i, n, t);
      _batch.add(
        SpriteAtlas.ball,
        x,
        y,
        r * 2.15 * taper * head,
        (c & 0x00FFFFFF) | a8,
      );
    }
    _batch.flush(canvas, atlas, _atlasPaint);

    _paintEyes(canvas, sn, r);
    if (high && !sn.isPlayer) _paintName(canvas, sn, r);
  }

  void _paintEyes(Canvas canvas, Snake sn, double r) {
    final hx = sn.headX, hy = sn.headY;
    final ca = math.cos(sn.angle), sa = math.sin(sn.angle);
    // Eyes sit forward on the head, perpendicular to the heading.
    final fwd = r * 0.42, side = r * 0.5;
    final er = r * 0.42;
    final blinking = sn.blink < 0;
    var lx = sn.isPlayer ? ca : sn.lookX, ly = sn.isPlayer ? sa : sn.lookY;
    if (lx == 0 && ly == 0) {
      lx = ca;
      ly = sa;
    }
    _pupil.color = sn.skin.eyeColor;
    for (final sgn in const [-1.0, 1.0]) {
      final ex = hx + ca * fwd - sa * side * sgn;
      final ey = hy + sa * fwd + ca * side * sgn;
      if (blinking) {
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(ex, ey),
            width: er * 2.1,
            height: er * 0.5,
          ),
          _pupil,
        );
        continue;
      }
      canvas.drawCircle(Offset(ex, ey), er, _eyeWhite);
      canvas.drawCircle(
        Offset(ex + lx * er * 0.38, ey + ly * er * 0.38),
        er * 0.56,
        _pupil,
      );
      canvas.drawCircle(
        Offset(ex + lx * er * 0.38 - er * 0.18, ey + ly * er * 0.38 - er * 0.2),
        er * 0.18,
        _eyeWhite,
      );
    }
  }

  void _paintName(Canvas canvas, Snake sn, double r) {
    final tp = _labels[sn.id] ??= (TextPainter(
      text: TextSpan(
        text: sn.name,
        style: TextStyle(
          fontFamily: labelFontFamily,
          color: const Color(0xCCFFFFFF),
          fontSize: 15,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
          shadows: const [ui.Shadow(color: Color(0xAA000000), blurRadius: 4)],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout());
    tp.paint(canvas, Offset(sn.headX - tp.width / 2, sn.headY - r - 26));
  }

  void _paintParticles(Canvas canvas, Rect view) {
    final p = world.particles;
    for (var i = 0; i < p.capacity; i++) {
      final life = p.life[i];
      if (life <= 0) continue;
      final x = p.x[i], y = p.y[i];
      if (!view.contains(Offset(x, y))) continue;
      final f = life / p.maxLife[i];
      final a = (f * 255).round().clamp(0, 255);
      _batch.add(
        SpriteAtlas.dot,
        x,
        y,
        p.size[i] * (0.6 + f * 0.8) * 2,
        (a << 24) | (p.color[i] & 0x00FFFFFF),
      );
    }
    _batch.flush(canvas, atlas, _additive);
  }

  @override
  bool shouldRepaint(covariant GamePainter old) =>
      old.world != world || old.quality != quality || old.arena != arena;
}
