import 'package:flutter/material.dart';

/// App color constants for VolantisLive
/// The navy and azure of the logo. Every screen should take its colours from here.
class AppColors {
  AppColors._();

  // Primary Colors
  static const Color primary = Color(0xFF1FA8FF);
  static const Color primaryLight = Color(0xFF7CCBFF);
  static const Color primaryDark = Color(0xFF0A5FB4);

  /// Text and icons on top of [primary]
  static const Color onPrimary = Color(0xFF04162B);

  // Secondary Colors
  static const Color secondary = Color(0xFF1A2740);
  static const Color secondaryLight = Color(0xFF26375A);
  static const Color secondaryDark = Color(0xFF101A2E);

  // Accent Colors
  static const Color accent = Color(0xFF1FA8FF);
  static const Color accentLight = Color(0xFF7CCBFF);
  static const Color accentDark = Color(0xFF0A5FB4);

  // Background Colors (Dark Theme)
  static const Color background = Color(0xFF070E1C);
  static const Color surface = Color(0xFF101A2E);
  static const Color surfaceVariant = Color(0xFF1A2740);
  static const Color cardBackground = Color(0xFF101A2E);

  // Text Colors
  static const Color textPrimary = Color(0xFFF3F7FD);
  static const Color textSecondary = Color(0xFFA9B8CF);
  static const Color textTertiary = Color(0xFF7C8DA8);
  static const Color textHint = Color(0xFF7C8DA8);

  // Status Colors
  static const Color success = Color(0xFF4CAF50);
  static const Color error = Color(0xFFFF5252);
  static const Color warning = Color(0xFFFFB74D);
  static const Color info = Color(0xFF29B6F6);

  // Live Indicator
  static const Color live = Color(0xFFF5403D);
  static const Color liveBackground = Color(0x33F5403D);

  // Gradient Colors
  static const List<Color> primaryGradient = [
    Color(0xFF0A5FB4),
    Color(0xFF1FA8FF),
  ];

  static const List<Color> darkGradient = [
    Color(0xFF101A2E),
    Color(0xFF070E1C),
  ];

  // Player Colors
  static const Color playerBackground = Color(0xFF070E1C);
  static const Color progressBarBackground = Color(0xFF26375A);
  static const Color progressBarActive = Color(0xFF1FA8FF);

  // Divider
  static const Color divider = Color(0xFF1E2C47);

  // Shimmer
  static const Color shimmerBase = Color(0xFF101A2E);
  static const Color shimmerHighlight = Color(0xFF1A2740);
}