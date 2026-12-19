import 'snake_model.dart';

/// Difficulty bands: 20 levels each.
enum Difficulty {
  beginner('Beginner'),
  easy('Easy'),
  medium('Medium'),
  hard('Hard'),
  expert('Expert');

  const Difficulty(this.label);

  final String label;

  /// Levels 1–20 beginner, 21–40 easy, … 81+ expert.
  static Difficulty forLevel(int number) {
    final band = ((number - 1) ~/ 20).clamp(0, Difficulty.values.length - 1);
    return Difficulty.values[band];
  }
}

/// A puzzle definition, loaded from assets/levels/levels.json.
class LevelModel {
  LevelModel({
    required this.number,
    required this.width,
    required this.height,
    required Set<GridPos> walls,
    required List<SnakeModel> snakes,
  }) : walls = Set.unmodifiable(walls),
       snakes = List.unmodifiable(snakes);

  final int number;
  final int width;
  final int height;
  final Set<GridPos> walls;
  final List<SnakeModel> snakes;

  Difficulty get difficulty => Difficulty.forLevel(number);

  bool inBounds(GridPos p) =>
      p.x >= 0 && p.y >= 0 && p.x < width && p.y < height;

  Map<String, dynamic> toJson() => {
    'n': number,
    'w': width,
    'h': height,
    'walls': [for (final w in walls) w.toJson()],
    'snakes': [for (final s in snakes) s.toJson()],
  };

  factory LevelModel.fromJson(Map<String, dynamic> json) {
    final snakesJson = json['snakes'] as List<dynamic>;
    return LevelModel(
      number: (json['n'] as num).toInt(),
      width: (json['w'] as num).toInt(),
      height: (json['h'] as num).toInt(),
      walls: {
        for (final w in (json['walls'] as List<dynamic>? ?? const []))
          GridPos.fromJson(w as List<dynamic>),
      },
      snakes: [
        for (var i = 0; i < snakesJson.length; i++)
          SnakeModel.fromJson(i, snakesJson[i] as Map<String, dynamic>),
      ],
    );
  }
}
