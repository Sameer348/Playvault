import 'dart:typed_data';

/// Fixed-size particle pool (world space). The oldest particle is
/// recycled when full, so effects never allocate during play.
class ParticleField {
  ParticleField(this.capacity)
    : x = Float64List(capacity),
      y = Float64List(capacity),
      vx = Float64List(capacity),
      vy = Float64List(capacity),
      life = Float64List(capacity),
      maxLife = Float64List(capacity),
      size = Float64List(capacity),
      color = Int32List(capacity);

  final int capacity;
  final Float64List x, y, vx, vy, life, maxLife, size;
  final Int32List color;
  int _next = 0;

  /// Global multiplier set from graphics quality / reduced motion.
  double density = 1;

  void emit(
    double px,
    double py,
    double pvx,
    double pvy,
    double lifeS,
    double sz,
    int argb,
  ) {
    final i = _next;
    _next = (_next + 1) % capacity;
    x[i] = px;
    y[i] = py;
    vx[i] = pvx;
    vy[i] = pvy;
    life[i] = lifeS;
    maxLife[i] = lifeS;
    size[i] = sz;
    color[i] = argb;
  }

  void update(double dt) {
    final drag = 1 - 2.2 * dt;
    for (var i = 0; i < capacity; i++) {
      if (life[i] <= 0) continue;
      life[i] -= dt;
      x[i] += vx[i] * dt;
      y[i] += vy[i] * dt;
      vx[i] *= drag;
      vy[i] *= drag;
    }
  }

  void clear() => life.fillRange(0, capacity, 0);
}
