import 'package:flutter/material.dart';

/// Design tokens for the luxury light-theme ResQ AI Home experience
abstract class HomeLightTheme {
  // Page canvas & surface backgrounds (Phase 6.5 Porcelain & Clean White)
  static const Color porcelain = Color(0xFFFFFCF4);       // Reference Porcelain #FFFCF4
  static const Color pageBackground = Color(0xFFFFFCF4);   // Clean, warm porcelain background
  static const Color cardSurface = Color(0xFFFFFFFF);     // Pure white card surfaces
  static const Color cardSurfaceSubtle = Color(0xFFF9F6EE); // Subtle porcelain well
  static const Color cardSurfaceWarm = Color(0xFFFFF8F0);   // Soft warm orange/porcelain tint

  // Typography (Phase 6.5 Navy Blue & Charcoal)
  static const Color navyBlue = Color(0xFF0B192C);       // Authoritative Deep Navy #0B192C
  static const Color textPrimary = Color(0xFF0B192C);    // Deep refined navy
  static const Color textSecondary = Color(0xFF475569);  // Slate 600 secondary
  static const Color textMuted = Color(0xFF64748B);      // Slate 500 caption

  // Borders & Dividers
  static const Color borderLight = Color(0xFFEDE7DC);    // Light porcelain border
  static const Color borderSubtle = Color(0xFFDDD6C9);   // Medium neutral border
  static const Color surfaceBorder = Color(0xFFEDE7DC);  // Card & surface stroke border
  static const Color divider = Color(0xFFEDE7DC);

  // Phase 6.5 Reference Accent: Neon Orange (#FF6115)
  static const Color neonOrange = Color(0xFFFF6115);     // Reference Neon Orange #FF6115
  static const Color neonOrangeLight = Color(0xFFFFF0EA);// Soft neon-orange tint
  static const Color neonOrangeBorder = Color(0xFFFFD2BE);// Delicate orange border
  static const Color neonOrangeDark = Color(0xFFE04E07);  // High contrast active/pressed state

  // Semantic & Accents (used with restraint)
  static const Color emergencyRed = Color(0xFFDC2626);   // Professional crimson red
  static const Color emergencyRedLight = Color(0xFFFEF2F2); // Soft red background tint
  static const Color emergencyRedBorder = Color(0xFFFECACA);

  static const Color intelBlue = Color(0xFF0284C7);      // Intelligence cyan-blue
  static const Color intelBlueLight = Color(0xFFF0F9FF);  // Soft blue background tint
  static const Color intelBlueBorder = Color(0xFFBAE6FD);

  static const Color volunteerGreen = Color(0xFF059669); // Elegant emerald green
  static const Color volunteerGreenLight = Color(0xFFECFDF5); // Soft green tint
  static const Color volunteerGreenBorder = Color(0xFFA7F3D0);

  static const Color purpleAccent = Color(0xFF7C3AED);
  static const Color purpleLight = Color(0xFFF5F3FF);

  static const Color amberAccent = Color(0xFFD97706);
  static const Color amberLight = Color(0xFFFFFBEB);

  // Shadows
  static List<BoxShadow> get cardShadow => [
    BoxShadow(
      color: const Color(0xFF0F172A).withValues(alpha: 0.04),
      blurRadius: 16,
      offset: const Offset(0, 4),
    ),
    BoxShadow(
      color: const Color(0xFF0F172A).withValues(alpha: 0.02),
      blurRadius: 4,
      offset: const Offset(0, 1),
    ),
  ];

  static List<BoxShadow> get floatingShadow => [
    BoxShadow(
      color: const Color(0xFF0F172A).withValues(alpha: 0.08),
      blurRadius: 20,
      offset: const Offset(0, 8),
    ),
    BoxShadow(
      color: const Color(0xFF0F172A).withValues(alpha: 0.04),
      blurRadius: 6,
      offset: const Offset(0, 2),
    ),
  ];
}
