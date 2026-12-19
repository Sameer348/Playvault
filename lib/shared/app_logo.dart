import 'dart:math';

import 'package:flutter/material.dart';

/// Original vector logo: a gold play mark inside a cream vault dial on an
/// emerald field. The same painter draws the in-app logo and, through
/// tool/render_brand_test.dart, the store and launcher icons.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 64});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: const CustomPaint(painter: BrandMarkPainter(rounded: true)),
  );
}

/// Brand colours are fixed: the logo looks the same in every theme.
abstract final class BrandColors {
  static const fieldLight = Color(0xFF34A877);
  static const fieldDark = Color(0xFF0F4F37);
  static const cream = Color(0xFFF2EBDD);
  static const gold = Color(0xFFE6B85C);
  static const goldDeep = Color(0xFFC9932F);
}

class BrandMarkPainter extends CustomPainter {
  const BrandMarkPainter({
    this.rounded = false,
    this.drawField = true,
    this.drawMark = true,
    this.markScale = 1,
  });

  /// Clip to a rounded tile (in-app logo). Store icons are full-bleed.
  final bool rounded;
  final bool drawField;
  final bool drawMark;

  /// Shrinks the dial, e.g. to fit Android's adaptive-icon safe zone.
  final double markScale;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final r = Offset.zero & size;
    if (rounded) {
      canvas.clipRRect(RRect.fromRectAndRadius(r, Radius.circular(s * 0.26)));
    }
    if (drawField) paintField(canvas, r);
    if (drawMark) paintMark(canvas, r.center, s * markScale);
  }

  static void paintField(Canvas canvas, Rect r) {
    final s = r.width;
    canvas.drawRect(
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.45),
          radius: 1.25,
          colors: const [BrandColors.fieldLight, BrandColors.fieldDark],
        ).createShader(r),
    );
    // Soft light from the top left gives the tile some depth.
    canvas.drawCircle(
      r.topLeft + Offset(s * 0.2, s * 0.12),
      s * 0.55,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: 0.12),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(
          Rect.fromCircle(
            center: r.topLeft + Offset(s * 0.2, s * 0.12),
            radius: s * 0.55,
          ),
        ),
    );
  }

  /// The dial and play mark, centred on [c], sized for a field of width [s].
  static void paintMark(Canvas canvas, Offset c, double s) {
    final ring = s * 0.30;
    final shadow = Paint()
      ..color = Colors.black.withValues(alpha: 0.22)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.02);

    // Outer guide ring with four gold studs, like a vault dial.
    canvas.drawCircle(
      c,
      s * 0.375,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.012
        ..color = BrandColors.cream.withValues(alpha: 0.35),
    );
    for (var i = 0; i < 4; i++) {
      final a = i * pi / 2 - pi / 4;
      final p = c + Offset(cos(a), sin(a)) * (s * 0.375);
      canvas.drawCircle(p, s * 0.03, shadow);
      canvas.drawCircle(p, s * 0.026, Paint()..color = BrandColors.gold);
    }

    // Main dial.
    canvas.drawCircle(
      c + Offset(0, s * 0.012),
      ring,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.06
        ..color = Colors.black.withValues(alpha: 0.18)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.012),
    );
    canvas.drawCircle(
      c,
      ring,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.06
        ..color = BrandColors.cream,
    );
    // Tick marks inside the dial.
    final tick = Paint()
      ..color = BrandColors.cream.withValues(alpha: 0.45)
      ..strokeWidth = s * 0.008
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 24; i++) {
      final a = i * pi / 12;
      final d = Offset(cos(a), sin(a));
      canvas.drawLine(
        c + d * (ring - s * 0.055),
        c + d * (ring - s * (i % 6 == 0 ? 0.085 : 0.07)),
        tick,
      );
    }

    // Gold play mark with rounded corners, centred on its centroid.
    final h = ring * 0.95;
    final tri = Path()
      ..moveTo(c.dx - h * 0.38, c.dy - h * 0.5)
      ..lineTo(c.dx + h * 0.62, c.dy)
      ..lineTo(c.dx - h * 0.38, c.dy + h * 0.5)
      ..close();
    final round = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = s * 0.05;
    canvas.drawPath(
      tri.shift(Offset(0, s * 0.012)),
      round
        ..color = Colors.black.withValues(alpha: 0.2)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.012),
    );
    final bounds = tri.getBounds();
    final gold = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [BrandColors.gold, BrandColors.goldDeep],
      ).createShader(bounds);
    canvas.drawPath(tri, gold);
    canvas.drawPath(
      tri,
      Paint()
        ..shader = gold.shader
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = s * 0.05,
    );
  }

  @override
  bool shouldRepaint(covariant BrandMarkPainter old) =>
      old.rounded != rounded ||
      old.drawField != drawField ||
      old.drawMark != drawMark ||
      old.markScale != markScale;
}
