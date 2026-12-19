import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

/// White sprites drawn once at startup and tinted per instance with
/// [ui.BlendMode.modulate], so hundreds of orbs, segments and particles
/// render in a handful of batched drawRawAtlas calls.
class SpriteAtlas {
  SpriteAtlas._(this.image);

  static const double cell = 128;
  static const int glow = 0;
  static const int orb = 1;
  static const int ball = 2;
  static const int dot = 3;

  final ui.Image image;

  static Rect rectOf(int sprite) => Rect.fromLTWH(sprite * cell, 0, cell, cell);

  static Future<SpriteAtlas> create() async {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    const h = cell / 2;

    // 0: soft glow.
    c.drawCircle(
      const Offset(h, h),
      h,
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(h, h),
          h,
          [
            const Color(0xAAFFFFFF),
            const Color(0x33FFFFFF),
            const Color(0x00FFFFFF),
          ],
          [0, 0.45, 1],
        ),
    );

    // 1: glossy orb.
    const o = Offset(cell + h, h);
    c.drawCircle(
      o,
      h * 0.62,
      Paint()
        ..shader = ui.Gradient.radial(
          o.translate(-h * 0.18, -h * 0.2),
          h * 0.7,
          [
            const Color(0xFFFFFFFF),
            const Color(0xFFE8E8E8),
            const Color(0xFFB0B0B0),
          ],
          [0, 0.55, 1],
        ),
    );
    c.drawCircle(
      o.translate(-h * 0.2, -h * 0.22),
      h * 0.16,
      Paint()..color = const Color(0xFFFFFFFF),
    );

    // 2: shaded body ball (lit from the upper left).
    const b = Offset(cell * 2 + h, h);
    c.drawCircle(
      b,
      h * 0.96,
      Paint()
        ..shader = ui.Gradient.radial(
          b.translate(-h * 0.3, -h * 0.35),
          h * 1.25,
          [
            const Color(0xFFFFFFFF),
            const Color(0xFFEDEDED),
            const Color(0xFFBDBDBD),
            const Color(0xFF8A8A8A),
          ],
          [0, 0.4, 0.82, 1],
        ),
    );
    c.drawOval(
      Rect.fromCenter(
        center: b.translate(-h * 0.28, -h * 0.42),
        width: h * 0.7,
        height: h * 0.34,
      ),
      Paint()..color = const Color(0x66FFFFFF),
    );

    // 3: particle dot.
    const d = Offset(cell * 3 + h, h);
    c.drawCircle(
      d,
      h * 0.9,
      Paint()
        ..shader = ui.Gradient.radial(
          d,
          h * 0.9,
          [
            const Color(0xFFFFFFFF),
            const Color(0xCCFFFFFF),
            const Color(0x00FFFFFF),
          ],
          [0, 0.35, 1],
        ),
    );

    final pic = rec.endRecording();
    final img = await pic.toImage((cell * 4).toInt(), cell.toInt());
    pic.dispose();
    return SpriteAtlas._(img);
  }
}

/// Reusable instance buffer for one drawRawAtlas call.
class AtlasBatch {
  Float32List _xf = Float32List(1024);
  Float32List _rects = Float32List(1024);
  Int32List _colors = Int32List(256);
  int length = 0;

  void clear() => length = 0;

  /// Adds a sprite centred at (x, y) drawn [size] world units wide.
  void add(int sprite, double x, double y, double size, int argb) {
    if ((length + 1) * 4 > _xf.length) _grow();
    final scale = size / SpriteAtlas.cell;
    final k = length * 4;
    const half = SpriteAtlas.cell / 2;
    _xf[k] = scale;
    _xf[k + 1] = 0;
    _xf[k + 2] = x - half * scale;
    _xf[k + 3] = y - half * scale;
    final left = sprite * SpriteAtlas.cell;
    _rects[k] = left;
    _rects[k + 1] = 0;
    _rects[k + 2] = left + SpriteAtlas.cell;
    _rects[k + 3] = SpriteAtlas.cell;
    _colors[length] = argb;
    length++;
  }

  void _grow() {
    final xf = Float32List(_xf.length * 2)..setRange(0, _xf.length, _xf);
    final rc = Float32List(_rects.length * 2)
      ..setRange(0, _rects.length, _rects);
    final co = Int32List(_colors.length * 2)
      ..setRange(0, _colors.length, _colors);
    _xf = xf;
    _rects = rc;
    _colors = co;
  }

  void flush(Canvas canvas, SpriteAtlas atlas, Paint paint) {
    if (length == 0) return;
    canvas.drawRawAtlas(
      atlas.image,
      Float32List.sublistView(_xf, 0, length * 4),
      Float32List.sublistView(_rects, 0, length * 4),
      Int32List.sublistView(_colors, 0, length),
      BlendMode.modulate,
      null,
      paint,
    );
    length = 0;
  }
}
