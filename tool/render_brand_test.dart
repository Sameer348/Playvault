// Renders the launcher and store icons from the in-app brand painter:
//   build/brand/icon_1024.png          full-bleed opaque icon (iOS, Play)
//   build/brand/adaptive_fg_1024.png    Android adaptive foreground (mark only)
//   build/brand/adaptive_bg_1024.png    Android adaptive background (field)
//   build/brand/mark_1024.png           transparent mark for store graphics
// Run: flutter test tool/render_brand_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/shared/app_logo.dart';

Future<void> _render(String name, CustomPainter p, {int px = 1024}) async {
  final rec = ui.PictureRecorder();
  p.paint(Canvas(rec), Size.square(px.toDouble()));
  final img = await rec.endRecording().toImage(px, px);
  final png = await img.toByteData(format: ui.ImageByteFormat.png);
  File('build/brand/$name.png')
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(png!.buffer.asUint8List());
}

void main() {
  test('render brand icons', () async {
    await _render('icon_1024', const BrandMarkPainter());
    // Adaptive icons: launchers mask to as little as the inner 66 %, so the
    // mark is shrunk to sit well inside that circle.
    await _render(
      'adaptive_fg_1024',
      const BrandMarkPainter(drawField: false, markScale: 0.68),
    );
    await _render('adaptive_bg_1024', const BrandMarkPainter(drawMark: false));
    await _render('mark_1024', const BrandMarkPainter(drawField: false));
  });
}
