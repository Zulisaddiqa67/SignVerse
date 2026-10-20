import 'package:flutter/material.dart';

abstract final class AppColors {
  static const primaryBlue = Color(0xFF3898F5);
  static const electricCyan = Color(0xFF00D2FF);
  static const softIndigo = Color(0xFF6A75F0);
  static const darkNavy = Color(0xFF1C2942);
  static const visorNavy = Color(0xFF101B33);
  static const secondaryText = Color(0xFF7B849B);
  static const mainBackground = Color(0xFFF5F8FF);
  static const paleBlue = Color(0xFFEAF5FF);
  static const lightLavender = Color(0xFFF2EEFF);
  static const cardBorder = Color(0xFFDCE8FA);
  static const glassBorder = Color(0xB3FFFFFF);
  static const glassFill = Color(0xCCFFFFFF);
  static const white = Color(0xFFFFFFFF);
  static const success = Color(0xFF2EAD78);
  static const warning = Color(0xFFF2A93B);
  static const emergency = Color(0xFFE74C5B);

  static const backgroundGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFFEEF6FF),
      Color(0xFFF4F0FF),
      Color(0xFFEAF6FF),
      Color(0xFFF9FBFF),
    ],
  );

  static const glassGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xE6FFFFFF),
      Color(0xB8F5F9FF),
    ],
  );

  static const primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF5CC8FF),
      Color(0xFF3898F5),
      Color(0xFF4E73F8),
    ],
  );
}
