import 'package:flutter/painting.dart';

import '../../../../../../app/theme.dart' as hub;

/// The colours the ported Prism Pour renderer asks for, mapped onto the
/// Playvault palette (the standalone app used neon cyan and purple).
abstract final class AppColors {
  static Color get accent => hub.AppColors.emerald;
  static Color get gold => hub.AppColors.gold;
}
