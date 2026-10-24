import 'package:flutter/material.dart';

/// Zaad POS design tokens, mirrored from the POS client (`lib/theme/zaad_theme.dart`
/// and `lib/core/constants/colors.dart`) so the console looks like part of the POS.
/// Keep these values in sync with the POS; this package cannot import it.
abstract final class ZaadTokens {
  static const primary = Color(0xFF3B4863);
  static const primaryDark = Color(0xFF2F3A50);
  static const primaryLight = Color(0xFFE8ECF2);

  static const ink = Color(0xFF1B2740);
  static const text = Color(0xFF1C273C);
  static const hint = Color(0xFF9A9A9A);
  static const muted = Color(0xFF7B8499);

  static const scaffold = Color(0xFFF9F9F9);
  static const bg = Color(0xFFEEF0F4);
  static const surface = Color(0xFFF6F7F9);
  static const card = Color(0xFFFFFFFF);
  static const line = Color(0xFFE5E8EF);
  static const line2 = Color(0xFFEDF0F5);
  static const hoverBorder = Color(0xFFD2D8E4);

  static const accentBlue = Color(0xFF185FA5);
  static const accentBlueBg = Color(0xFFE6F1FB);
  static const emerald = Color(0xFF1FA463);
  static const emeraldBg = Color(0xFFEAF7F0);
  static const coral = Color(0xFFE5484D);
  static const coralBg = Color(0xFFFCECEC);

  /// Font family registered by the host app (POS) or the standalone runner.
  static const fontFamily = 'Poppins';

  static const radiusSm = 10.0;
  static const radiusMd = 14.0;
  static const radiusLg = 20.0;
}
