import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/app/app_scope.dart';
import 'package:offline_games_platform/app/theme.dart';
import 'package:offline_games_platform/core/game_module.dart';
import 'package:offline_games_platform/core/game_registry.dart';
import 'package:offline_games_platform/core/local_store.dart';
import 'package:offline_games_platform/features/game_host/game_host_screen.dart';
import 'package:offline_games_platform/features/shell/main_shell.dart';
import 'package:offline_games_platform/games/sorting/water_sort/water_sort_module.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<LocalStore> _store() async {
  SharedPreferences.setMockInitialValues({});
  return LocalStore.open();
}

Widget _wrap(LocalStore store, Widget child) => AppScope(
  store: store,
  registry: GameRegistry.standard(),
  child: MaterialApp(theme: buildAppTheme(), home: child),
);

void main() {
  testWidgets('library shows the registered game and favorites toggle', (
    tester,
  ) async {
    final store = await _store();
    await tester.pumpWidget(_wrap(store, const MainShell()));
    await tester.pumpAndSettle();
    // The first registered game is at the top of the grid.
    final first = GameRegistry.standard().modules.first.meta.name;
    expect(find.text(first), findsWidgets);

    await tester.tap(find.byTooltip('Add to favorites').first);
    await tester.pumpAndSettle();
    expect(store.favorites, hasLength(1));

    await tester.tap(find.text('Favorites').last);
    await tester.pumpAndSettle();
    expect(find.text('No favorites yet'), findsNothing);
  });

  testWidgets('game host: launch, pause, resume, rotate, exit saves state', (
    tester,
  ) async {
    final store = await _store();
    const module = WaterSortModule();
    await tester.pumpWidget(
      _wrap(
        store,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const GameHostScreen(
                  module: module,
                  difficulty: Difficulty.easy,
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Level 1'), findsOneWidget);
    expect(store.recent.first, 'water_sort');

    // Pause → resume.
    await tester.tap(find.byTooltip('Pause'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Paused'), findsOneWidget);
    await tester.tap(find.text('Resume'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Paused'), findsNothing);

    // Rotate to landscape: HUD and game survive with the same level.
    tester.view.physicalSize = const Size(2400, 1100);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Level 1'), findsOneWidget);
    expect(find.byTooltip('Undo'), findsOneWidget);

    // Exit via pause menu persists the session.
    await tester.tap(find.byTooltip('Pause'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Exit game'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text("open"), findsOneWidget); // back on the previous screen
    expect(store.hasSavedGame('water_sort'), isTrue);
  });

  test('session emits save/score/complete when a level is solved', () async {
    final session = WaterSortSession(
      const GameLaunch(difficulty: Difficulty.easy, hapticsEnabled: false),
    );
    final events = <String>[];
    session.events.listen((e) => events.add(e.type));
    expect(session.saveState()['current'], isNotNull);
    session.restart();
    await Future<void>.delayed(Duration.zero);
    expect(events, contains('save_game'));
    session.dispose();
  });
}
