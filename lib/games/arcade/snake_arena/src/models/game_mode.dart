import 'package:flutter/material.dart';

enum GameMode { classic, endless, timeChallenge, survival, practice }

enum Difficulty { easy, normal, hard, expert }

extension GameModeInfo on GameMode {
  String get title => switch (this) {
    GameMode.classic => 'Classic',
    GameMode.endless => 'Endless',
    GameMode.timeChallenge => 'Time Challenge',
    GameMode.survival => 'Survival',
    GameMode.practice => 'Practice',
  };

  String get tagline => switch (this) {
    GameMode.classic => 'Grow, outsmart rivals, top the board. One life.',
    GameMode.endless => 'Rivals keep coming and get smarter every minute.',
    GameMode.timeChallenge =>
      'Eat as much as you can before the clock runs out. Crashing costs time.',
    GameMode.survival => 'Waves of ever-tougher hunters. Stay alive.',
    GameMode.practice => 'Relaxed rivals, soft walls, instant respawn.',
  };

  IconData get icon => switch (this) {
    GameMode.classic => Icons.all_inclusive_rounded,
    GameMode.endless => Icons.trending_up_rounded,
    GameMode.timeChallenge => Icons.timer_rounded,
    GameMode.survival => Icons.shield_rounded,
    GameMode.practice => Icons.school_rounded,
  };

  Color get accent => switch (this) {
    GameMode.classic => const Color(0xFF39FF88),
    GameMode.endless => const Color(0xFF2EE6FF),
    GameMode.timeChallenge => const Color(0xFFFFC93C),
    GameMode.survival => const Color(0xFFFF4D6A),
    GameMode.practice => const Color(0xFF9B5CFF),
  };

  /// Whether a result in this mode can set the global best score.
  bool get countsForBest => this != GameMode.practice;
}

extension DifficultyInfo on Difficulty {
  String get title => switch (this) {
    Difficulty.easy => 'Easy',
    Difficulty.normal => 'Normal',
    Difficulty.hard => 'Hard',
    Difficulty.expert => 'Expert',
  };
}
