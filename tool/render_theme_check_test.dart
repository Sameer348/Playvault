// Renders every game in both themes to build/theme_check/ for a visual
// contrast review. Run: flutter test tool/render_theme_check_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/app/theme.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/core/game_registry.dart';

void main() {
  for (final (name, palette) in [
    ('light', AppPalette.lightMode),
    ('dark', AppPalette.dark),
  ]) {
    for (final module in GameRegistry.standard().modules) {
      testWidgets('${module.meta.id} $name', (tester) async {
        AppColors.palette = palette;
        tester.view.physicalSize = const Size(390, 760);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final s = module.createSession(
          const GameLaunch(difficulty: Difficulty.easy, hapticsEnabled: false),
        );
        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              theme: buildAppTheme(),
              home: Scaffold(body: Builder(builder: s.buildView)),
            ),
          ),
        );
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.runAsync(() async {
          final b =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final img = await b.toImage();
          final png = await img.toByteData(format: ui.ImageByteFormat.png);
          final f = File('build/theme_check/${name}_${module.meta.id}.png');
          f.createSync(recursive: true);
          f.writeAsBytesSync(png!.buffer.asUint8List());
        });
        await tester.pumpWidget(const SizedBox());
        s.dispose();
        await tester.pump(const Duration(seconds: 1));
        AppColors.palette = AppPalette.dark;
      });
    }
  }
}
