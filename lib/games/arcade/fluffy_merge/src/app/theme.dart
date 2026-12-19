import 'package:flutter/painting.dart';

import '../core/constants/app_colors.dart';

/// Text styles used inside the jar. The standalone app bundled Fredoka and
/// Nunito; the hub ships no fonts, so the platform's rounded system font
/// is used with the same sizes and weights.
abstract final class AppText {
  static TextStyle display(double size, {Color color = AppColors.textDark}) =>
      TextStyle(
        fontSize: size,
        fontWeight: FontWeight.w800,
        color: color,
        height: 1.1,
      );
}
