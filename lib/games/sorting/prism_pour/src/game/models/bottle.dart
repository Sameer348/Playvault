/// Pure-Dart game models. Nothing in `lib/game/` may import Flutter, so the
/// engine, solver and generator can run in tests, isolates and CLI tools.
library;

/// One unit of liquid inside a bottle.
class Layer {
  const Layer(this.color, {this.hidden = false});

  /// Index into the liquid palette (0-based).
  final int color;

  /// Hidden layers are drawn as "?" until they become the top of a bottle.
  final bool hidden;

  Layer revealed() => hidden ? Layer(color) : this;

  @override
  bool operator ==(Object other) =>
      other is Layer && other.color == color && other.hidden == hidden;

  @override
  int get hashCode => Object.hash(color, hidden);

  @override
  String toString() => hidden ? '?$color' : '$color';
}

/// Visual family of a bottle. Purely cosmetic except where noted.
enum BottleShape {
  /// Rounded body, soft shoulders and a neck.
  classic,

  /// Bulb-shaped laboratory flask.
  flask,

  /// Straight tall cylinder (used by 5-unit levels).
  cylinder,

  /// Small test-tube style vial (usually capacity 2).
  vial,
}

/// An immutable bottle. [layers] are ordered bottom → top.
class Bottle {
  Bottle({
    required this.capacity,
    List<Layer> layers = const [],
    this.shape = BottleShape.classic,
    this.tint,
  }) : layers = List.unmodifiable(layers) {
    if (capacity <= 0) {
      throw ArgumentError.value(capacity, 'capacity', 'must be positive');
    }
    if (layers.length > capacity) {
      throw ArgumentError('Bottle overfilled: ${layers.length} > $capacity');
    }
  }

  final int capacity;
  final List<Layer> layers;
  final BottleShape shape;

  /// When non-null this is a *tinted* bottle: it only accepts this colour.
  final int? tint;

  bool get isEmpty => layers.isEmpty;
  bool get isFull => layers.length >= capacity;
  int get freeSpace => capacity - layers.length;
  Layer? get top => layers.isEmpty ? null : layers.last;

  /// Number of contiguous, *visible* top layers sharing the top colour.
  /// Hidden layers always break the run: the player cannot pour what they
  /// cannot see.
  int get topRun {
    if (layers.isEmpty) return 0;
    final t = layers.last;
    if (t.hidden) return 0;
    var n = 0;
    for (var i = layers.length - 1; i >= 0; i--) {
      final l = layers[i];
      if (l.hidden || l.color != t.color) break;
      n++;
    }
    return n;
  }

  bool get hasHidden => layers.any((l) => l.hidden);

  /// All layers share one colour (ignores the hidden flag).
  bool get isUniform =>
      layers.isNotEmpty && layers.every((l) => l.color == layers.first.color);

  Bottle copyWith({List<Layer>? layers, int? capacity}) => Bottle(
    capacity: capacity ?? this.capacity,
    layers: layers ?? this.layers,
    shape: shape,
    tint: tint,
  );

  /// Compact signature used for hashing / duplicate detection.
  String get signature {
    final b = StringBuffer()
      ..write(capacity)
      ..write(tint == null ? '' : 't$tint')
      ..write(':');
    for (final l in layers) {
      if (l.hidden) b.write('?');
      b.write(String.fromCharCode(97 + l.color));
    }
    return b.toString();
  }

  Map<String, Object?> toJson() => {
    'c': capacity,
    's': shape.index,
    if (tint != null) 't': tint,
    'l': [for (final l in layers) l.hidden ? -(l.color + 1) : l.color],
  };

  factory Bottle.fromJson(Map<String, Object?> j) => Bottle(
    capacity: j['c'] as int,
    shape: BottleShape.values[(j['s'] as int?) ?? 0],
    tint: j['t'] as int?,
    layers: [
      for (final v in (j['l'] as List).cast<int>())
        v < 0 ? Layer(-v - 1, hidden: true) : Layer(v),
    ],
  );

  @override
  String toString() => 'Bottle($signature)';
}
