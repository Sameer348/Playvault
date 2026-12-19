import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../favorites/favorites_screen.dart';
import '../home/home_screen.dart';
import '../library/library_screen.dart';
import '../settings/settings_screen.dart';

/// Bottom navigation in portrait; a navigation rail in landscape.
class MainShell extends StatefulWidget {
  const MainShell({super.key, this.initialIndex = 0});

  /// Tab to open on, e.g. Settings after the theme changes.
  final int initialIndex;

  static const settingsIndex = 3;
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late int _index = widget.initialIndex;
  final _libraryKey = GlobalKey<LibraryScreenState>();

  static const _dest = [
    (Icons.home_outlined, Icons.home_rounded, 'Home'),
    (Icons.grid_view_outlined, Icons.grid_view_rounded, 'Library'),
    (Icons.favorite_border_rounded, Icons.favorite_rounded, 'Favorites'),
    (Icons.settings_outlined, Icons.settings_rounded, 'Settings'),
  ];

  void _openLibrary({String? query}) {
    setState(() => _index = 1);
    if (query != null) _libraryKey.currentState?.setQuery(query);
  }

  @override
  Widget build(BuildContext context) {
    final wide =
        MediaQuery.sizeOf(context).width > MediaQuery.sizeOf(context).height;
    final pages = IndexedStack(
      index: _index,
      children: [
        // Hidden tabs stay alive in the stack; only the visible one may
        // take part in hero flights, or the same game card would appear
        // twice under one tag.
        for (final (i, page) in [
          HomeScreen(
            onSearch: (q) => _openLibrary(query: q),
            onSeeAll: _openLibrary,
          ),
          LibraryScreen(key: _libraryKey),
          const FavoritesScreen(),
          const SettingsScreen(),
        ].indexed)
          HeroMode(enabled: i == _index, child: page),
      ],
    );

    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _index,
              onDestinationSelected: (i) => setState(() => _index = i),
              labelType: NavigationRailLabelType.all,
              groupAlignment: -0.6,
              destinations: [
                for (final d in _dest)
                  NavigationRailDestination(
                    icon: Icon(d.$1),
                    selectedIcon: Icon(d.$2),
                    label: Text(d.$3),
                  ),
              ],
            ),
            VerticalDivider(width: 1, color: AppColors.outline),
            Expanded(child: pages),
          ],
        ),
      );
    }
    return Scaffold(
      body: pages,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          for (final d in _dest)
            NavigationDestination(
              icon: Icon(d.$1),
              selectedIcon: Icon(d.$2),
              label: d.$3,
            ),
        ],
      ),
    );
  }
}
