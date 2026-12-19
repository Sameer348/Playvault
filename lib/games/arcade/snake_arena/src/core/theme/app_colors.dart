import 'package:flutter/painting.dart';

import '../../../../../../app/theme.dart' as hub;

/// Maps the colours the ported joystick asks for onto the Playvault palette
/// (no neon cyan: the hub uses emerald and gold).
abstract final class AppColors {
  static Color get cyan => hub.AppColors.emerald;
  static Color get gold => hub.AppColors.gold;
  static const Color knobIdle = Color(0xFFA9B7AD);
}
