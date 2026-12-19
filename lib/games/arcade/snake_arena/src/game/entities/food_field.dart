import 'dart:math' as math;
import 'dart:typed_data';

/// All food orbs, stored as dense parallel typed arrays (a pool).
///
/// Orbs eaten during a frame are only flagged; [compact] packs the arrays
/// at the end of the frame so grid indices stay valid while collisions run.
class FoodField {
  FoodField(this.capacity)
    : x = Float64List(capacity),
      y = Float64List(capacity),
      value = Float64List(capacity),
      radius = Float64List(capacity),
      phase = Float64List(capacity),
      age = Float64List(capacity),
      color = Int32List(capacity),
      eaten = Uint8List(capacity);

  final int capacity;
  final Float64List x, y, value, radius, phase, age;
  final Int32List color;
  final Uint8List eaten;
  int count = 0;

  /// Visual radius for an orb worth [v] mass.
  static double radiusFor(double v) => 4.5 + math.sqrt(v) * 3.2;

  /// Adds an orb. Returns false when the pool is full.
  bool spawn(double px, double py, double v, int argb, double ph) {
    if (count >= capacity) return false;
    final i = count++;
    x[i] = px;
    y[i] = py;
    value[i] = v;
    radius[i] = radiusFor(v);
    phase[i] = ph;
    age[i] = 0;
    color[i] = argb;
    eaten[i] = 0;
    return true;
  }

  void markEaten(int i) => eaten[i] = 1;

  void tick(double dt) {
    for (var i = 0; i < count; i++) {
      age[i] += dt;
    }
  }

  void compact() {
    var w = 0;
    for (var r = 0; r < count; r++) {
      if (eaten[r] != 0) continue;
      if (w != r) {
        x[w] = x[r];
        y[w] = y[r];
        value[w] = value[r];
        radius[w] = radius[r];
        phase[w] = phase[r];
        age[w] = age[r];
        color[w] = color[r];
        eaten[w] = 0;
      }
      w++;
    }
    count = w;
  }

  void clear() => count = 0;
}
