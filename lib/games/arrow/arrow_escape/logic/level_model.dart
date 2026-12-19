// Ported from arrow_escape_puzzle (same author). Pure Dart.
/// Level data model. Pure Dart.
library;

import 'arrow_model.dart';

/// A complete puzzle definition.
///
/// JSON keys are deliberately short because 1000 levels ship as assets:
/// `id`, `w` (world), `gw`/`gh` (grid size), `d` (difficulty 1-10),
/// `p` (par moves), `a` (arrows as `[x, y, dir, len]`), `s` (solution ids).
class LevelModel {
  const LevelModel({
    required this.id,
    required this.worldId,
    required this.width,
    required this.height,
    required this.arrows,
    required this.difficulty,
    required this.solution,
    required this.par,
    this.dailyKey,
  });

  final int id;
  final int worldId;
  final int width;
  final int height;
  final List<ArrowModel> arrows;

  /// 1 (Beginner) .. 10 (Ultimate).
  final int difficulty;

  /// A verified removal order (arrow ids) that clears the board.
  final List<int> solution;

  /// Par move count (the minimum possible: one tap per arrow).
  final int par;

  /// Set for daily puzzles: the local date key `yyyy-mm-dd`.
  final String? dailyKey;

  bool get isDaily => dailyKey != null;

  Map<String, dynamic> toJson() => {
    'id': id,
    'w': worldId,
    'gw': width,
    'gh': height,
    'd': difficulty,
    'p': par,
    'a': [for (final a in arrows) a.toJson()],
    's': solution,
  };

  factory LevelModel.fromJson(Map<String, dynamic> json, {String? dailyKey}) {
    final rawArrows = json['a'] as List<dynamic>;
    return LevelModel(
      id: json['id'] as int,
      worldId: json['w'] as int,
      width: json['gw'] as int,
      height: json['gh'] as int,
      difficulty: json['d'] as int,
      par: json['p'] as int,
      arrows: [
        for (var i = 0; i < rawArrows.length; i++)
          ArrowModel.fromJson(i, rawArrows[i] as List<dynamic>),
      ],
      solution: [for (final s in json['s'] as List<dynamic>) s as int],
      dailyKey: dailyKey,
    );
  }
}
