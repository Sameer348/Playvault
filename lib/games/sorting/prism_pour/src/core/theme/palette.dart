import 'package:flutter/material.dart';

/// Liquid colours. Chosen for strong separation in hue *and* lightness so
/// neighbouring colours stay distinguishable; the optional symbol overlay
/// (Settings → Colour symbols) helps colour-vision-deficient players.
class LiquidPalette {
  LiquidPalette._();

  static const List<Color> colors = [
    Color(0xFFE8344E), // ruby
    Color(0xFFFF8A2B), // tangerine
    Color(0xFFFFD23F), // sunflower
    Color(0xFF8BD63B), // lime
    Color(0xFF16A877), // emerald
    Color(0xFF2EC4E6), // aqua
    Color(0xFF3A5BFF), // royal blue
    Color(0xFF9150F0), // violet
    Color(0xFFF45FC2), // orchid
    Color(0xFF8B5A3C), // cocoa
    Color(0xFFEDEFF5), // pearl
    Color(0xFFC9B4FF), // lavender
  ];

  static const List<String> names = [
    'Ruby',
    'Tangerine',
    'Sunflower',
    'Lime',
    'Emerald',
    'Aqua',
    'Royal',
    'Violet',
    'Orchid',
    'Cocoa',
    'Pearl',
    'Lavender',
  ];

  /// Symbols drawn on layers when colour symbols are enabled.
  static const List<String> symbols = [
    '●',
    '▲',
    '■',
    '◆',
    '★',
    '✚',
    '♥',
    '☾',
    '✿',
    '⬣',
    '✦',
    '◐',
  ];

  static const Color hidden = Color(0xFF3B4160);

  static Color of(int i) => colors[i % colors.length];

  /// Lighter / darker variants used for the cylindrical liquid shading.
  static Color highlight(Color c) => Color.lerp(c, Colors.white, 0.38)!;
  static Color shade(Color c) => Color.lerp(c, Colors.black, 0.32)!;
}
