/// Word Search: a letter grid with hidden words. Pure Dart.
library;

import 'dart:math';

/// Themed word lists bundled with the app (upper case, letters only).
const wordThemes = <String, List<String>>{
  'Animals': [
    'TIGER',
    'ZEBRA',
    'HORSE',
    'CAMEL',
    'EAGLE',
    'OTTER',
    'PANDA',
    'RABBIT',
    'MONKEY',
    'GIRAFFE',
    'LION',
    'BEAR',
    'WOLF',
    'DEER',
    'GOAT',
    'SHEEP',
    'FALCON',
    'TURTLE',
    'PARROT',
    'DONKEY',
    'LEOPARD',
    'BEAVER',
    'MOOSE',
  ],
  'Fruits': [
    'APPLE',
    'MANGO',
    'GRAPE',
    'LEMON',
    'PEACH',
    'MELON',
    'BANANA',
    'CHERRY',
    'ORANGE',
    'GUAVA',
    'PAPAYA',
    'APRICOT',
    'PLUM',
    'KIWI',
    'LIME',
    'FIG',
    'DATES',
    'COCONUT',
    'LYCHEE',
    'PEAR',
    'BERRY',
    'QUINCE',
  ],
  'Space': [
    'PLANET',
    'COMET',
    'GALAXY',
    'ORBIT',
    'MOON',
    'STAR',
    'SATURN',
    'VENUS',
    'MARS',
    'NEBULA',
    'ROCKET',
    'METEOR',
    'ECLIPSE',
    'COSMOS',
    'JUPITER',
    'SOLAR',
    'LUNAR',
    'ASTEROID',
    'GRAVITY',
    'PLUTO',
    'URANUS',
  ],
  'Ocean': [
    'WHALE',
    'SHARK',
    'CORAL',
    'WAVE',
    'TIDE',
    'SQUID',
    'OYSTER',
    'SEAL',
    'DOLPHIN',
    'REEF',
    'SHELL',
    'ANCHOR',
    'ISLAND',
    'LAGOON',
    'CRAB',
    'SALMON',
    'TUNA',
    'KELP',
    'HARBOR',
    'PEARL',
    'SAILOR',
    'OCTOPUS',
  ],
  'Sports': [
    'CRICKET',
    'TENNIS',
    'HOCKEY',
    'SOCCER',
    'GOLF',
    'RUGBY',
    'BOXING',
    'CHESS',
    'SKIING',
    'ROWING',
    'KARATE',
    'POLO',
    'CYCLING',
    'DIVING',
    'ARCHERY',
    'FENCING',
    'SQUASH',
    'SURFING',
    'BOWLING',
    'RACING',
  ],
  'Kitchen': [
    'SPOON',
    'FORK',
    'KNIFE',
    'PLATE',
    'BOWL',
    'OVEN',
    'KETTLE',
    'TOASTER',
    'PAN',
    'LADLE',
    'WHISK',
    'GRATER',
    'CUP',
    'MUG',
    'TEAPOT',
    'SIEVE',
    'BLENDER',
    'APRON',
    'NAPKIN',
    'SPATULA',
    'FRIDGE',
    'STOVE',
  ],
  'Weather': [
    'RAIN',
    'SNOW',
    'STORM',
    'CLOUD',
    'SUNNY',
    'WINDY',
    'THUNDER',
    'FOGGY',
    'BREEZE',
    'FROST',
    'HAIL',
    'SLEET',
    'RAINBOW',
    'TORNADO',
    'DRIZZLE',
    'MONSOON',
    'HUMID',
    'CHILLY',
    'BLIZZARD',
    'SHOWER',
    'MIST',
  ],
  'Nature': [
    'FOREST',
    'RIVER',
    'VALLEY',
    'DESERT',
    'MEADOW',
    'CANYON',
    'GLACIER',
    'JUNGLE',
    'STREAM',
    'BRANCH',
    'FLOWER',
    'PEBBLE',
    'HILL',
    'LAKE',
    'CAVE',
    'MOSS',
    'FERN',
    'PINE',
    'MAPLE',
    'WILLOW',
    'BLOSSOM',
    'SUMMIT',
  ],
};

class PlacedWord {
  const PlacedWord(this.word, this.start, this.dr, this.dc);
  final String word;
  final int start;
  final int dr;
  final int dc;
}

class WordSearch {
  WordSearch._(this.rows, this.cols, this.grid, this.words, this.theme);

  final int rows;
  final int cols;
  final List<String> grid;
  final List<PlacedWord> words;
  final String theme;

  /// Indexes into [words] of the words found so far, in finding order.
  final List<int> found = [];

  bool get isComplete => found.length == words.length;

  /// Cells covered by a word.
  List<int> cellsOf(PlacedWord w) => [
    for (var k = 0; k < w.word.length; k++)
      w.start + (k * w.dr) * cols + k * w.dc,
  ];

  /// Cells from [a] to [b] when they lie on one of the 8 straight lines.
  List<int>? line(int a, int b) {
    final r0 = a ~/ cols, c0 = a % cols, r1 = b ~/ cols, c1 = b % cols;
    final dr = (r1 - r0).sign, dc = (c1 - c0).sign;
    final n = max((r1 - r0).abs(), (c1 - c0).abs());
    if (r0 != r1 && c0 != c1 && (r1 - r0).abs() != (c1 - c0).abs()) {
      return null;
    }
    return [for (var k = 0; k <= n; k++) (r0 + k * dr) * cols + c0 + k * dc];
  }

  /// Tries the selection from [a] to [b]; returns the word index when it
  /// matches a word not found yet (either way round).
  int? select(int a, int b) {
    final cells = line(a, b);
    if (cells == null || cells.length < 2) return null;
    for (var i = 0; i < words.length; i++) {
      if (found.contains(i)) continue;
      final w = cellsOf(words[i]);
      if (w.length != cells.length) continue;
      final same = _eq(w, cells) || _eq(w.reversed.toList(), cells);
      if (same) {
        found.add(i);
        return i;
      }
    }
    return null;
  }

  static bool _eq(List<int> a, List<int> b) {
    for (var k = 0; k < a.length; k++) {
      if (a[k] != b[k]) return false;
    }
    return true;
  }

  /// Builds a puzzle. [directions] limits word directions: 2 (right, down),
  /// 4 (+ the two left-to-right diagonals), 8 (all, including
  /// backwards).
  static WordSearch generate({
    required int rows,
    required int cols,
    required int count,
    required int directions,
    String? theme,
    int? seed,
  }) {
    final rng = Random(seed);
    final themeName =
        theme ?? wordThemes.keys.elementAt(rng.nextInt(wordThemes.length));
    final dirs = <(int, int)>[
      (0, 1), (1, 0), //
      if (directions >= 4) ...[(1, 1), (-1, 1)],
      if (directions >= 8) ...[(0, -1), (-1, 0), (-1, -1), (1, -1)],
    ];
    final fit = max(rows, cols);
    for (var attempt = 0; attempt < 60; attempt++) {
      final pool = [
        for (final w in wordThemes[themeName]!)
          if (w.length <= fit) w,
      ]..shuffle(rng);
      final chosen = pool.take(count).toList()
        ..sort((a, b) => b.length.compareTo(a.length));
      final grid = List<String>.filled(rows * cols, '');
      final placed = <PlacedWord>[];
      var ok = true;
      for (final w in chosen) {
        final p = _place(w, grid, rows, cols, dirs, rng);
        if (p == null) {
          ok = false;
          break;
        }
        placed.add(p);
      }
      if (!ok) continue;
      const abc = 'ABCDEFGHIJKLMNOPRSTUWY';
      for (var i = 0; i < grid.length; i++) {
        if (grid[i].isEmpty) grid[i] = abc[rng.nextInt(abc.length)];
      }
      final g = WordSearch._(rows, cols, grid, placed, themeName);
      // Filler letters must not spell a second copy of any word.
      if (g._ambiguous()) continue;
      return g;
    }
    throw StateError('Could not build a word search');
  }

  static PlacedWord? _place(
    String w,
    List<String> grid,
    int rows,
    int cols,
    List<(int, int)> dirs,
    Random rng,
  ) {
    final options = <PlacedWord>[];
    var overlapBest = -1;
    for (final (dr, dc) in dirs) {
      for (var r = 0; r < rows; r++) {
        for (var c = 0; c < cols; c++) {
          final er = r + dr * (w.length - 1), ec = c + dc * (w.length - 1);
          if (er < 0 || er >= rows || ec < 0 || ec >= cols) continue;
          var overlap = 0, fits = true;
          for (var k = 0; k < w.length; k++) {
            final ch = grid[(r + dr * k) * cols + c + dc * k];
            if (ch.isEmpty) continue;
            if (ch != w[k]) {
              fits = false;
              break;
            }
            overlap++;
          }
          if (!fits) continue;
          // Prefer some crossings, but keep variety.
          final score = min(overlap, 1);
          if (score > overlapBest) {
            overlapBest = score;
            options.clear();
          }
          if (score == overlapBest) {
            options.add(PlacedWord(w, r * cols + c, dr, dc));
          }
        }
      }
    }
    if (options.isEmpty) return null;
    final p = options[rng.nextInt(options.length)];
    for (var k = 0; k < w.length; k++) {
      grid[p.start + (k * p.dr) * cols + k * p.dc] = w[k];
    }
    return p;
  }

  bool _ambiguous() {
    const all = [
      (0, 1),
      (1, 0),
      (1, 1),
      (-1, 1),
      (0, -1),
      (-1, 0),
      (-1, -1),
      (1, -1),
    ];
    for (final w in words) {
      var hits = 0;
      for (var s = 0; s < grid.length; s++) {
        for (final (dr, dc) in all) {
          final r = s ~/ cols, c = s % cols;
          final er = r + dr * (w.word.length - 1),
              ec = c + dc * (w.word.length - 1);
          if (er < 0 || er >= rows || ec < 0 || ec >= cols) continue;
          var ok = true;
          for (var k = 0; k < w.word.length && ok; k++) {
            ok = grid[(r + dr * k) * cols + c + dc * k] == w.word[k];
          }
          if (ok) hits++;
        }
      }
      // A palindrome-free word appears exactly once.
      if (hits != 1) return true;
    }
    return false;
  }

  Map<String, Object?> toJson() => {
    'r': rows,
    'c': cols,
    'g': grid.join(),
    'theme': theme,
    'w': [
      for (final w in words) [w.word, w.start, w.dr, w.dc],
    ],
    'f': List.of(found),
  };

  static WordSearch? fromJson(Map<String, Object?> j) {
    try {
      final rows = j['r']! as int, cols = j['c']! as int;
      final g = (j['g']! as String).split('');
      if (g.length != rows * cols) return null;
      final words = [
        for (final w in (j['w']! as List).cast<List>())
          PlacedWord(w[0] as String, w[1] as int, w[2] as int, w[3] as int),
      ];
      final s = WordSearch._(rows, cols, g, words, j['theme']! as String);
      for (final w in words) {
        final cells = s.cellsOf(w);
        if (cells.any((i) => i < 0 || i >= g.length)) return null;
        for (var k = 0; k < cells.length; k++) {
          if (g[cells[k]] != w.word[k]) return null;
        }
      }
      for (final f in (j['f']! as List).cast<int>()) {
        if (f >= 0 && f < words.length && !s.found.contains(f)) s.found.add(f);
      }
      return s;
    } catch (_) {
      return null;
    }
  }
}
