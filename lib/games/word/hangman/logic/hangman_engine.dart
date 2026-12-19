/// Hangman: guess a hidden word one letter at a time. Pure Dart.
library;

import 'dart:math';

import '../../word_search/logic/word_search_engine.dart' show wordThemes;

class Hangman {
  Hangman(this.word, this.theme, this.lives) : guessed = {};

  Hangman._(this.word, this.theme, this.lives, this.guessed, this.hints);

  /// A random word from the bundled themes whose length suits [minLen] and
  /// [maxLen]. [avoid] lists recent words not to repeat.
  factory Hangman.random({
    required int lives,
    int minLen = 3,
    int maxLen = 20,
    Iterable<String> avoid = const [],
    Random? rng,
  }) {
    rng ??= Random();
    final pool = [
      for (final e in wordThemes.entries)
        for (final w in e.value)
          if (w.length >= minLen && w.length <= maxLen) (w, e.key),
    ];
    final fresh = pool.where((p) => !avoid.contains(p.$1)).toList();
    final pick = (fresh.isEmpty
        ? pool
        : fresh)[rng.nextInt((fresh.isEmpty ? pool : fresh).length)];
    return Hangman(pick.$1, pick.$2, lives);
  }

  final String word;
  final String theme;
  final int lives;
  final Set<String> guessed;

  /// Hints taken; each costs a life.
  int hints = 0;

  int get misses => guessed.where((l) => !word.contains(l)).length;
  int get wrong => misses + hints;
  int get livesLeft => lives - wrong;
  bool get isWon => word.split('').every(guessed.contains);
  bool get isLost => !isWon && wrong >= lives;
  bool get isOver => isWon || isLost;

  /// The word with unguessed letters as underscores.
  String get masked =>
      word.split('').map((c) => guessed.contains(c) ? c : '_').join();

  /// Guesses [letter]. Returns true for a hit, false for a miss, null when
  /// the letter was already tried or the game is over.
  bool? guess(String letter) {
    final l = letter.toUpperCase();
    if (isOver || l.length != 1 || !RegExp('[A-Z]').hasMatch(l)) return null;
    if (!guessed.add(l)) return null;
    return word.contains(l);
  }

  /// Reveals one missing letter (costs a life). Returns it, or null.
  String? hint(Random rng) {
    if (isOver || livesLeft <= 1) return null;
    final missing = word
        .split('')
        .where((c) => !guessed.contains(c))
        .toSet()
        .toList();
    if (missing.isEmpty) return null;
    final l = missing[rng.nextInt(missing.length)];
    guessed.add(l);
    hints++;
    return l;
  }

  Map<String, Object?> toJson() => {
    'w': word,
    'th': theme,
    'l': lives,
    'g': guessed.toList(),
    'h': hints,
  };

  static Hangman? fromJson(Map<String, Object?> j) {
    try {
      final w = j['w']! as String;
      if (!RegExp(r'^[A-Z]+$').hasMatch(w)) return null;
      return Hangman._(
        w,
        j['th']! as String,
        j['l']! as int,
        (j['g']! as List).cast<String>().toSet(),
        (j['h'] as int?) ?? 0,
      );
    } catch (_) {
      return null;
    }
  }
}
