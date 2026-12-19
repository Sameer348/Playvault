import 'dart:math' as math;

import '../../core/constants/game_constants.dart';

/// Smooth follow camera with size-based zoom-out and optional shake.
class GameCamera {
  double x = 0, y = 0;

  /// World-to-screen scale (pixels per world unit).
  double scale = 1;
  double _zoom = 1;
  double shake = 0;
  bool reducedMotion = false;
  double _t = 0;

  /// Visible area in world units, updated by [update].
  double viewW = 1, viewH = 1;

  void snapTo(double tx, double ty) {
    x = tx;
    y = ty;
  }

  void update({
    required double targetX,
    required double targetY,
    required double snakeRadius,
    required double screenW,
    required double screenH,
    required double dt,
  }) {
    _t += dt;
    final follow = 1 - math.exp(-dt * 7);
    x += (targetX - x) * follow;
    y += (targetY - y) * follow;
    // Zoom out gently as the snake grows.
    final wantZoom = 1 + (snakeRadius - 11) / 23 * 0.75;
    _zoom += (wantZoom - _zoom) * (1 - math.exp(-dt * 1.5));
    final shortSide = math.min(screenW, screenH);
    scale = shortSide / (GameConstants.baseViewSpan * _zoom);
    viewW = screenW / scale;
    viewH = screenH / scale;
    if (shake > 0) shake = math.max(0, shake - dt * 3);
  }

  void addShake(double amount) {
    if (reducedMotion) return;
    shake = math.min(1, shake + amount);
  }

  double get shakeX => shake == 0 ? 0 : math.sin(_t * 61) * shake * 9;
  double get shakeY => shake == 0 ? 0 : math.cos(_t * 53) * shake * 9;
}
