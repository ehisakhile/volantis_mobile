import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';

/// The app palette under the names the Connect screens use
class ConnectColors {
  ConnectColors._();

  // Background & surface
  static const Color bg = AppColors.background;
  static const Color bgSubtle = AppColors.surface;
  static const Color bgCard = AppColors.surface;
  static const Color surfaceLight = AppColors.surfaceVariant;

  // Text
  static const Color text = AppColors.textPrimary;
  static const Color textSecondary = AppColors.textSecondary;
  static const Color textTertiary = AppColors.textTertiary;

  // Interactive
  static const Color accent = AppColors.primary;
  static const Color accentHover = AppColors.primaryLight;
  static const Color accentDark = Color(0xFF12395F);

  // Semantic
  static const Color success = Color(0xFF16A34A);
  static const Color error = Color(0xFFDC2626);
  static const Color warning = Color(0xFFCA8A04);

  // Borders & dividers
  static const Color border = AppColors.secondaryLight;
  static const Color borderHover = Color(0xFF38507D);

  // Secondary colors
  static const Color accentPurple = AppColors.primaryLight;
  static const Color accentBlue = AppColors.primary;

  // Utility
  static const Color disabled = Color(0xFF4B5563);
  static const Color shadow = Color(0x26000000); // Approximate shadow color
}
