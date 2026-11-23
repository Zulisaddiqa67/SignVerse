import 'package:flutter/material.dart';

abstract final class AppColors {
  // ── Primary Colors ───────────────────────────────────────────────────────
  static const primaryLavender = Color(0xFFA78BFA);
  static const softPurple = Color(0xFFC4B5FD);
  static const deepPurple = Color(0xFF6D5BD0);
  static const blushPink = Color(0xFFF4A7C3);
  static const softPink = Color(0xFFFCE4EC);

  // ── Background Colors ────────────────────────────────────────────────────
  static const mainBackground = Color(0xFFF5F2FF);
  static const secondaryBackground = Color(0xFFF8F5FF);
  static const coolBlueBackground = Color(0xFFEAF2FF);
  static const softPinkBackground = Color(0xFFFFF0F5);

  // ── Accent Colors ────────────────────────────────────────────────────────
  static const accentBlue = Color(0xFFA5C8FF);
  static const accentCyan = Color(0xFF9DECF0);
  static const white = Color(0xFFFFFFFF);
  static const darkText = Color(0xFF29243A);
  static const secondaryText = Color(0xFF77738A);

  // ── Status Colors (retained for safety/emergency clarity) ────────────────
  static const success = Color(0xFF2EAD78);
  static const warning = Color(0xFFF2A93B);
  static const emergency = Color(0xFFEF536B);

  // ── Legacy Aliases (kept for compatibility with existing widget references)
  static const primaryBlue = primaryLavender;
  static const darkNavy = darkText;
  static const electricCyan = accentCyan;
  static const softIndigo = deepPurple;
  static const paleBlue = Color(0xFFF0ECFF);
  static const lightLavender = Color(0xFFEDE9FF);
  static const cardBorder = Color(0xFFE2DAFF);
  static const glassBorder = Color(0xB3FFFFFF);
  static const glassFill = Color(0xCCFFFFFF);

  // ── Gradients ────────────────────────────────────────────────────────────

  /// Soft three-stop background: lavender → pink → cool blue
  static const backgroundGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    stops: [0.0, 0.5, 1.0],
    colors: [
      Color(0xFFE9DEFF), // soft lavender top-left
      Color(0xFFFCEAF2), // blush pink center
      Color(0xFFE5EEFF), // cool blue bottom-right
    ],
  );

  /// Frosted glass surface gradient
  static const glassGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xE8FFFFFF),
      Color(0xC8F5F0FF),
    ],
  );

  /// Primary action gradient — deep purple → lavender
  static const primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF8B6CF7), // richer purple
      Color(0xFFA78BFA), // primary lavender
      Color(0xFFC4B5FD), // soft purple
    ],
  );

  /// Blush pink accent gradient
  static const pinkGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFFF4A7C3),
      Color(0xFFFCE4EC),
    ],
  );
}
