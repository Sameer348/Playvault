import 'dart:math' as math;
import 'dart:ui';

import '../../models/arena_theme.dart';
import 'sprite_atlas.dart';

/// Draws an arena theme in world space: floor, grid, animated
/// decorations and the glowing boundary. Decorations are generated per
/// world tile from a hash, so nothing is stored and nothing allocates.
class ArenaRenderer {
  ArenaRenderer(this.theme)
    : _grid = Paint()
        ..color = theme.grid
        ..strokeWidth = 2,
      _gridBold = Paint()
        ..color = theme.grid.withValues(alpha: (theme.grid.a * 2).clamp(0, 1))
        ..strokeWidth = 3,
      _decor = Paint()
        ..color = theme.decorColor
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
      _decorFill = Paint()..color = theme.decorColor;

  final ArenaTheme theme;
  final Paint _grid;
  final Paint _gridBold;
  final Paint _decor;
  final Paint _decorFill;
  final Paint _border = Paint()..style = PaintingStyle.stroke;
  final Paint _outside = Paint()..style = PaintingStyle.stroke;
  final Path _hex = Path();

  static const double gridSize = 80;
  static const double tile = 360;

  late final Paint _outerFill = Paint()..color = theme.bgOuter;
  Paint? _floor;
  double _floorR = 0;

  void paintFloor(Canvas canvas, double arenaR, Rect view) {
    canvas.drawRect(view, _outerFill);
    if (_floor == null || _floorR != arenaR) {
      _floorR = arenaR;
      _floor = Paint()
        ..shader = Gradient.radial(Offset.zero, arenaR, [
          theme.bgInner,
          Color.lerp(theme.bgInner, theme.bgOuter, 0.55)!,
        ]);
    }
    canvas.drawCircle(Offset.zero, arenaR, _floor!);
  }

  void paintGrid(Canvas canvas, Rect view, double scale) {
    final x0 = (view.left / gridSize).floor() * gridSize;
    final y0 = (view.top / gridSize).floor() * gridSize;
    switch (theme.gridStyle) {
      case GridStyle.lines:
      case GridStyle.circuit:
        _grid.strokeWidth = 1.2 / scale + 0.6;
        _gridBold.strokeWidth = 2 / scale + 0.8;
        for (var x = x0; x <= view.right; x += gridSize) {
          final bold =
              theme.gridStyle == GridStyle.circuit &&
              (x / gridSize).round() % 4 == 0;
          canvas.drawLine(
            Offset(x, view.top),
            Offset(x, view.bottom),
            bold ? _gridBold : _grid,
          );
        }
        for (var y = y0; y <= view.bottom; y += gridSize) {
          final bold =
              theme.gridStyle == GridStyle.circuit &&
              (y / gridSize).round() % 4 == 0;
          canvas.drawLine(
            Offset(view.left, y),
            Offset(view.right, y),
            bold ? _gridBold : _grid,
          );
        }
      case GridStyle.dots:
        final r = 2.4;
        for (var x = x0; x <= view.right; x += gridSize) {
          for (var y = y0; y <= view.bottom; y += gridSize) {
            canvas.drawCircle(Offset(x, y), r, _gridBold);
          }
        }
    }
  }

  /// Animated, theme-specific decorations inside the visible area.
  void paintDecor(
    Canvas canvas,
    Rect view,
    double t,
    double arenaR,
    AtlasBatch batch,
    SpriteAtlas atlas,
    Paint atlasPaint,
  ) {
    final tx0 = (view.left / tile).floor(), tx1 = (view.right / tile).floor();
    final ty0 = (view.top / tile).floor(), ty1 = (view.bottom / tile).floor();
    final r2 = (arenaR - 40) * (arenaR - 40);
    for (var ty = ty0; ty <= ty1; ty++) {
      for (var tx = tx0; tx <= tx1; tx++) {
        var h = _hash(tx, ty);
        final items = 2 + (h & 1);
        for (var k = 0; k < items; k++) {
          h = _next(h);
          final fx = (h & 0xFFFF) / 65535.0;
          final fy = ((h >> 16) & 0xFFFF) / 65535.0;
          h = _next(h);
          final f3 = (h & 0xFFFF) / 65535.0;
          final x = (tx + fx) * tile, y = (ty + fy) * tile;
          if (x * x + y * y > r2) continue;
          _item(canvas, x, y, f3, t, batch);
        }
      }
    }
    batch.flush(canvas, atlas, atlasPaint);
  }

  void _item(
    Canvas canvas,
    double x,
    double y,
    double f,
    double t,
    AtlasBatch batch,
  ) {
    final c = theme.decorColor;
    switch (theme.decor) {
      case ArenaDecor.neonHex:
        final a = 0.05 + 0.06 * (0.5 + 0.5 * math.sin(t * 1.2 + f * 12));
        _decor
          ..color = c.withValues(alpha: a)
          ..strokeWidth = 3;
        final r = 26 + f * 30;
        _hex.reset();
        for (var i = 0; i < 6; i++) {
          final ang = math.pi / 3 * i + math.pi / 6;
          final px = x + math.cos(ang) * r, py = y + math.sin(ang) * r;
          i == 0 ? _hex.moveTo(px, py) : _hex.lineTo(px, py);
        }
        _hex.close();
        canvas.drawPath(_hex, _decor);
      case ArenaDecor.stars:
        final tw =
            0.35 + 0.65 * (0.5 + 0.5 * math.sin(t * (1.5 + f * 3) + f * 20));
        batch.add(SpriteAtlas.dot, x, y, 5 + f * 6, _argb(c, tw));
        if (f > 0.85) {
          batch.add(
            SpriteAtlas.glow,
            x,
            y,
            260,
            _argb(const Color(0xFF7A4DFF), 0.10),
          );
        }
      case ArenaDecor.circuits:
        _decor
          ..color = c.withValues(alpha: 0.12)
          ..strokeWidth = 3;
        final len = 50 + f * 70;
        canvas.drawLine(Offset(x, y), Offset(x + len, y), _decor);
        canvas.drawLine(
          Offset(x + len, y),
          Offset(x + len, y + len * 0.6),
          _decor,
        );
        final pulse = 0.2 + 0.5 * (0.5 + 0.5 * math.sin(t * 3 + f * 30));
        batch.add(SpriteAtlas.dot, x, y, 14, _argb(c, pulse));
        batch.add(
          SpriteAtlas.dot,
          x + len,
          y + len * 0.6,
          10,
          _argb(c, pulse * 0.7),
        );
      case ArenaDecor.bubbles:
        final rise = (t * (18 + f * 20) + f * tile) % tile;
        _decor
          ..color = c.withValues(alpha: 0.13)
          ..strokeWidth = 2.5;
        canvas.drawCircle(
          Offset(x + math.sin(t + f * 9) * 10, y - rise),
          6 + f * 12,
          _decor,
        );
      case ArenaDecor.embers:
        final rise = (t * (25 + f * 30) + f * tile) % tile;
        final flick = 0.3 + 0.6 * (0.5 + 0.5 * math.sin(t * 9 + f * 40));
        batch.add(
          SpriteAtlas.dot,
          x + math.sin(t * 2 + f * 7) * 8,
          y - rise,
          7 + f * 6,
          _argb(c, flick),
        );
        if (f > 0.7) {
          _decor
            ..color = const Color(0xFFFF5A1F).withValues(alpha: 0.10)
            ..strokeWidth = 4;
          canvas.drawLine(Offset(x, y), Offset(x + 40 * f, y + 30), _decor);
          canvas.drawLine(
            Offset(x + 40 * f, y + 30),
            Offset(x + 20, y + 70),
            _decor,
          );
        }
      case ArenaDecor.fireflies:
        final fx = x + math.sin(t * 0.7 + f * 13) * 40;
        final fy = y + math.cos(t * 0.9 + f * 7) * 30;
        final glow = 0.2 + 0.7 * math.max(0, math.sin(t * 2 + f * 30));
        batch.add(SpriteAtlas.glow, fx, fy, 40, _argb(c, glow * 0.5));
        batch.add(SpriteAtlas.dot, fx, fy, 8, _argb(c, glow));
      case ArenaDecor.snow:
        final fall = (t * (20 + f * 18) + f * tile) % tile;
        batch.add(
          SpriteAtlas.dot,
          x + math.sin(t * 0.8 + f * 9) * 20,
          y + fall - tile / 2,
          6 + f * 6,
          _argb(c, 0.55),
        );
      case ArenaDecor.sprinkles:
        const cols = [
          Color(0xFFFF7EC8),
          Color(0xFFFFF07E),
          Color(0xFF7EFFE1),
          Color(0xFFB47EFF),
        ];
        final col = cols[(f * 4).floor().clamp(0, 3)];
        _decor
          ..color = col.withValues(alpha: 0.28)
          ..strokeWidth = 7;
        final ang = f * math.pi * 2 + t * 0.2;
        canvas.drawLine(
          Offset(x - math.cos(ang) * 9, y - math.sin(ang) * 9),
          Offset(x + math.cos(ang) * 9, y + math.sin(ang) * 9),
          _decor,
        );
    }
  }

  void paintBorder(Canvas canvas, double arenaR, double t, bool glow) {
    // Darken everything outside the arena.
    _outside
      ..color = theme.bgOuter.withValues(alpha: 0.9)
      ..strokeWidth = 4000;
    canvas.drawCircle(Offset.zero, arenaR + 2000, _outside);
    final pulse = 0.6 + 0.4 * math.sin(t * 2);
    if (glow) {
      _border
        ..color = theme.border.withValues(alpha: 0.18 * pulse)
        ..strokeWidth = 60;
      canvas.drawCircle(Offset.zero, arenaR + 10, _border);
      _border
        ..color = theme.border.withValues(alpha: 0.3 * pulse)
        ..strokeWidth = 24;
      canvas.drawCircle(Offset.zero, arenaR + 4, _border);
    }
    _border
      ..color = theme.border
      ..strokeWidth = 8;
    canvas.drawCircle(Offset.zero, arenaR, _border);
    _decorFill.color = theme.decorColor;
  }

  static int _argb(Color c, double alpha) {
    final a = (alpha.clamp(0.0, 1.0) * 255).round();
    return (a << 24) | (c.toARGB32() & 0x00FFFFFF);
  }

  static int _hash(int x, int y) {
    var h = (x * 374761393 + y * 668265263) & 0x7FFFFFFF;
    h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF;
    return h ^ (h >> 16);
  }

  static int _next(int h) => ((h * 1103515245 + 12345) & 0x7FFFFFFF);
}
