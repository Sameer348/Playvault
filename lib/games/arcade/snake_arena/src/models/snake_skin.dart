import 'dart:math' as math;
import 'dart:ui';

import 'unlock_rule.dart';

/// How a skin's colours are laid along the body.
enum SkinPattern {
  solid,
  stripes,
  bands,
  gradient,
  rainbow,
  dotted,
  pulse,
  split,
}

/// Optional particles a skin sheds while moving.
enum SkinEffect {
  none,
  sparkle,
  fire,
  frost,
  bubbles,
  stardust,
  electric,
  hearts,
}

class SnakeSkin {
  const SnakeSkin({
    required this.id,
    required this.name,
    required this.colors,
    this.pattern = SkinPattern.solid,
    this.effect = SkinEffect.none,
    this.eyeColor = const Color(0xFF111111),
    this.glow,
    this.unlock = const UnlockRule.free(),
  });

  final String id;
  final String name;
  final List<Color> colors;
  final SkinPattern pattern;
  final SkinEffect effect;
  final Color eyeColor;
  final Color? glow;
  final UnlockRule unlock;

  Color get primary => colors.first;
  Color get glowColor => glow ?? colors.first;

  /// ARGB colour of body segment [i] (0 = head) of a snake of [n]
  /// segments at time [t] seconds. Pure, allocation-free.
  int segmentColor(int i, int n, double t) {
    final c = colors;
    switch (pattern) {
      case SkinPattern.solid:
        return (i % 6 == 3 && c.length > 1) ? c[1].toARGB32() : c[0].toARGB32();
      case SkinPattern.stripes:
        return c[(i ~/ 3) % c.length].toARGB32();
      case SkinPattern.bands:
        return c[(i ~/ 6) % c.length].toARGB32();
      case SkinPattern.dotted:
        return (i % 4 == 0 ? c[1 % c.length] : c[0]).toARGB32();
      case SkinPattern.split:
        return c[(i % 2 == 0) ? 0 : 1 % c.length].toARGB32();
      case SkinPattern.gradient:
        final f = n <= 1 ? 0.0 : i / (n - 1);
        return _lerpList(c, f);
      case SkinPattern.rainbow:
        final f = ((i * 0.035) - t * 0.35) % 1.0;
        return _lerpList(c, f < 0 ? f + 1 : f, wrap: true);
      case SkinPattern.pulse:
        final wave = 0.5 + 0.5 * math.sin(i * 0.35 - t * 6);
        return lerpArgb(c[0].toARGB32(), c[1 % c.length].toARGB32(), wave);
    }
  }

  static int _lerpList(List<Color> c, double f, {bool wrap = false}) {
    if (c.length == 1) return c[0].toARGB32();
    final segs = wrap ? c.length : c.length - 1;
    final pos = (f.clamp(0.0, 0.9999)) * segs;
    final k = pos.floor();
    return lerpArgb(
      c[k % c.length].toARGB32(),
      c[(k + 1) % c.length].toARGB32(),
      pos - k,
    );
  }
}

/// Allocation-free blend of two ARGB ints.
int lerpArgb(int a, int b, double t) {
  int ch(int shift) {
    final x = (a >> shift) & 0xFF;
    final y = (b >> shift) & 0xFF;
    return (x + (y - x) * t).round().clamp(0, 255);
  }

  return (ch(24) << 24) | (ch(16) << 16) | (ch(8) << 8) | ch(0);
}
