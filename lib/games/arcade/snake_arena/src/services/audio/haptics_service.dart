import 'package:flutter/services.dart';

/// Vibration feedback through the platform's built-in haptics.
class HapticsService {
  HapticsService({this.enabled = true});
  bool enabled;

  void light() {
    if (enabled) HapticFeedback.lightImpact();
  }

  void medium() {
    if (enabled) HapticFeedback.mediumImpact();
  }

  void heavy() {
    if (enabled) HapticFeedback.heavyImpact();
  }

  void tick() {
    if (enabled) HapticFeedback.selectionClick();
  }
}
