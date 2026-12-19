// Ported from arrow_escape_puzzle (same author). Pure Dart.
/// Small deterministic PRNG (xorshift32). Pure Dart.
///
/// `dart:math`'s `Random(seed)` is not guaranteed to produce the same
/// sequence across SDK versions, so level and daily-puzzle generation use
/// this self-contained generator instead.
library;

class SeededRandom {
  SeededRandom(int seed) : _state = _mix(seed) {
    for (var i = 0; i < 8; i++) {
      _next();
    }
  }

  static const int _mask = 0xFFFFFFFF;
  int _state;

  static int _mix(int seed) {
    var h = (seed ^ 0x5bd1e995) & _mask;
    h = ((h ^ (h >> 16)) * 0x45d9f3b) & _mask;
    h = ((h ^ (h >> 16)) * 0x45d9f3b) & _mask;
    h = (h ^ (h >> 16)) & _mask;
    return h == 0 ? 0x1234567 : h;
  }

  int _next() {
    var x = _state;
    x ^= (x << 13) & _mask;
    x ^= x >> 17;
    x ^= (x << 5) & _mask;
    _state = x & _mask;
    return _state;
  }

  /// Uniform integer in `[0, max)`.
  int nextInt(int max) {
    if (max <= 0) throw ArgumentError.value(max, 'max');
    return _next() % max;
  }

  /// Uniform double in `[0, 1)`.
  double nextDouble() => _next() / 4294967296.0;

  /// Uniform integer in `[min, max]` (inclusive).
  int range(int min, int max) => min + nextInt(max - min + 1);
}
