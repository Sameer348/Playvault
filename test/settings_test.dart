import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/app/theme.dart';
import 'package:offline_games_platform/core/game_registry.dart';
import 'package:offline_games_platform/core/local_store.dart';
import 'package:offline_games_platform/features/legal/legal_screen.dart';
import 'package:offline_games_platform/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<LocalStore> _store([Map<String, Object> values = const {}]) async {
  SharedPreferences.setMockInitialValues(values);
  return LocalStore.open();
}

Future<void> _openSettings(WidgetTester tester, LocalStore store) async {
  tester.view.physicalSize = const Size(430, 932);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    PlayvaultApp(store: store, registry: GameRegistry.standard()),
  );
  await tester.pump(const Duration(seconds: 2)); // splash
  await tester.pumpAndSettle();
  await tester.tap(find.text('Settings').last);
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() => AppColors.palette = AppPalette.dark);

  testWidgets('sound, music and haptics switches save', (tester) async {
    final store = await _store();
    await _openSettings(tester, store);
    expect(store.soundOn, isTrue);
    await tester.tap(find.text('Sound effects'));
    await tester.pumpAndSettle();
    expect(store.soundOn, isFalse);
    await tester.tap(find.text('Background music'));
    await tester.pumpAndSettle();
    expect(store.musicOn, isTrue);
    await tester.tap(find.text('Haptic feedback'));
    await tester.pumpAndSettle();
    expect(store.hapticsOn, isFalse);
  });

  testWidgets('theme switch repaints the app and stays on Settings', (
    tester,
  ) async {
    final store = await _store();
    await _openSettings(tester, store);
    Color bg() => tester
        .widget<Material>(
          find
              .descendant(
                of: find.byType(Scaffold).first,
                matching: find.byType(Material),
              )
              .first,
        )
        .color!;
    expect(bg(), AppPalette.dark.background);

    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(store.themeMode, 'light');
    expect(AppColors.palette, same(AppPalette.lightMode));
    expect(bg(), AppPalette.lightMode.background);
    // Still on the Settings tab after the remount.
    expect(find.text('Theme'), findsOneWidget);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(bg(), AppPalette.dark.background);
  });

  testWidgets('stored light theme applies at start', (tester) async {
    final store = await _store({'set_theme': 'light'});
    await _openSettings(tester, store);
    expect(AppColors.palette, same(AppPalette.lightMode));
  });

  testWidgets('privacy policy and terms open as full pages', (tester) async {
    final store = await _store();
    await _openSettings(tester, store);
    await tester.scrollUntilVisible(find.text('Privacy Policy'), 200);
    await tester.tap(find.text('Privacy Policy'));
    await tester.pumpAndSettle();
    expect(find.textContaining('works completely offline'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('9. Contact'),
      300,
      scrollable: find
          .descendant(
            of: find.byType(LegalScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.textContaining('officiallsatyammishra'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Terms of Service'));
    await tester.pumpAndSettle();
    expect(find.text('1. Accepting these terms'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reset asks first, then clears everything', (tester) async {
    final store = await _store();
    await store.toggleFavorite('chess');
    await store.submitScore('2048', 500);
    await _openSettings(tester, store);
    await tester.scrollUntilVisible(find.text('Reset all progress'), 200);

    await tester.tap(find.text('Reset all progress'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(store.favorites, ['chess']);

    await tester.tap(find.text('Reset all progress'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(store.favorites, isEmpty);
    expect(store.bestScore('2048'), isNull);
    expect(find.text('All progress was reset'), findsOneWidget);
  });
}
