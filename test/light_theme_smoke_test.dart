import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/app/theme.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/core/game_registry.dart';

void main() {
  tearDown(() => AppColors.palette = AppPalette.dark);

  for (final module in GameRegistry.standard().modules) {
    testWidgets('${module.meta.name} renders in the light theme', (
      tester,
    ) async {
      AppColors.palette = AppPalette.lightMode;
      tester.view.physicalSize = const Size(430, 860);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final s = module.createSession(
        const GameLaunch(difficulty: Difficulty.easy, hapticsEnabled: false),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(body: Builder(builder: s.buildView)),
        ),
      );
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      s.dispose();
      await tester.pump(const Duration(seconds: 1));
    });
  }
}
