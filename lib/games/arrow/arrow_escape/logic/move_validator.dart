// Ported from arrow_escape_puzzle (same author). Pure Dart.
/// Decides whether a single arrow may escape. Pure Dart.
library;

import 'arrow_model.dart';
import 'collision_detector.dart';

/// Validates moves against the current board occupancy.
class MoveValidator {
  const MoveValidator(this.detector);

  final CollisionDetector detector;

  /// Scans the exit path of [arrow]. The arrow itself is excluded and
  /// removed arrows are never in the detector, so only live blockers count.
  PathScan check(ArrowModel arrow) => detector.scan(arrow);

  bool canEscape(ArrowModel arrow) => check(arrow).isClear;
}
