import 'dart:ui';

import 'unlock_rule.dart';

enum ArenaDecor {
  neonHex,
  stars,
  circuits,
  bubbles,
  embers,
  fireflies,
  snow,
  sprinkles,
}

enum GridStyle { lines, dots, circuit }

class ArenaTheme {
  const ArenaTheme({
    required this.id,
    required this.name,
    required this.bgInner,
    required this.bgOuter,
    required this.grid,
    required this.border,
    required this.foodColors,
    required this.decor,
    required this.decorColor,
    this.gridStyle = GridStyle.lines,
    this.unlock = const UnlockRule.free(),
  });

  final String id;
  final String name;
  final Color bgInner;
  final Color bgOuter;
  final Color grid;
  final Color border;
  final List<Color> foodColors;
  final ArenaDecor decor;
  final Color decorColor;
  final GridStyle gridStyle;
  final UnlockRule unlock;
}
