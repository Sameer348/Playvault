import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app/app_scope.dart';
import 'app/splash_screen.dart';
import 'app/theme.dart';
import 'core/app_audio.dart';
import 'core/game_registry.dart';
import 'core/local_store.dart';
import 'features/shell/main_shell.dart';

const appName = 'Playvault';
const appVersion = '1.0.0';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await LocalStore.open();
  final audio = AppAudio.instance..soundOn = store.soundOn;
  // Loading sounds must not hold up the first frame.
  audio.init().then((_) => audio.setMusic(store.musicOn));
  runApp(PlayvaultApp(store: store, registry: GameRegistry.standard()));
}

/// Palette for a stored theme choice ('dark', 'light' or 'system').
AppPalette paletteFor(String mode, Brightness platform) => switch (mode) {
  'light' => AppPalette.lightMode,
  'system' when platform == Brightness.light => AppPalette.lightMode,
  _ => AppPalette.dark,
};

class PlayvaultApp extends StatefulWidget {
  const PlayvaultApp({super.key, required this.store, required this.registry});
  final LocalStore store;
  final GameRegistry registry;

  @override
  State<PlayvaultApp> createState() => _PlayvaultAppState();
}

class _PlayvaultAppState extends State<PlayvaultApp>
    with WidgetsBindingObserver {
  /// Bumped on every theme change. A new key remounts the whole app, so
  /// every widget and painter picks up the new colours, including const
  /// widgets that a normal rebuild would skip.
  int _generation = 0;
  bool _music = false;
  bool _sound = true;

  LocalStore get _store => widget.store;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _music = _store.musicOn;
    _sound = _store.soundOn;
    _applyPalette();
    _store.addListener(_onStore);
  }

  @override
  void dispose() {
    _store.removeListener(_onStore);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Returns true if the palette changed.
  bool _applyPalette() {
    final platform =
        WidgetsBinding.instance.platformDispatcher.platformBrightness;
    final p = paletteFor(_store.themeMode, platform);
    final changed = !identical(p, AppColors.palette);
    AppColors.palette = p;
    final dark = p.brightness == Brightness.dark;
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        statusBarBrightness: dark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: p.surface,
        systemNavigationBarIconBrightness: dark
            ? Brightness.light
            : Brightness.dark,
      ),
    );
    return changed;
  }

  void _themeMaybeChanged() {
    if (_applyPalette()) setState(() => _generation++);
  }

  void _onStore() {
    _themeMaybeChanged();
    if (_store.musicOn != _music) {
      _music = _store.musicOn;
      AppAudio.instance.setMusic(_music);
    }
    if (_store.soundOn != _sound) {
      _sound = _store.soundOn;
      AppAudio.instance.soundOn = _sound;
    }
  }

  @override
  void didChangePlatformBrightness() => _themeMaybeChanged();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    AppAudio.instance.setForeground(state == AppLifecycleState.resumed);
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      store: _store,
      registry: widget.registry,
      child: MaterialApp(
        key: ValueKey(_generation),
        title: appName,
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        home: _generation == 0
            ? const SplashScreen()
            : const MainShell(initialIndex: MainShell.settingsIndex),
      ),
    );
  }
}
