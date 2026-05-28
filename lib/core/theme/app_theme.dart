import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppTheme {
  // Brand Colors
  static const Color background = Color(0xFF0F0E17);
  static const Color surface = Color(0xFF1E1C2A);
  static const Color surfaceLight = Color(0xFF2A283C);
  
  static const Color primary = Color(0xFF00F5FF);       // Neon Cyan
  static const Color secondary = Color(0xFFD600FF);     // Neon Magenta
  static const Color accent = Color(0xFFFFB800);        // Gold
  
  // Status Colors
  static const Color success = Color(0xFF00FF66);       // Emerald Green
  static const Color danger = Color(0xFFFF0055);        // Electric Red
  static const Color warning = Color(0xFFFF9900);       // Warm Orange
  static const Color info = Color(0xFF00AAFF);          // Sky Blue
  
  // Text Colors
  static const Color textPrimary = Color(0xFFFFFFFE);
  static const Color textSecondary = Color(0xFFA7A6B4);
  static const Color textMuted = Color(0xFF6B6A7A);

  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: background,
      primaryColor: primary,
      colorScheme: const ColorScheme.dark(
        primary: primary,
        secondary: secondary,
        background: background,
        surface: surface,
        error: danger,
        onPrimary: Color(0xFF000000),
        onSecondary: Color(0xFFFFFFFF),
        onSurface: textPrimary,
      ),
      textTheme: GoogleFonts.outfitTextTheme(
        ThemeData.dark().textTheme.copyWith(
          displayLarge: const TextStyle(color: textPrimary, fontWeight: FontWeight.bold, fontSize: 32),
          displayMedium: const TextStyle(color: textPrimary, fontWeight: FontWeight.bold, fontSize: 28),
          titleLarge: const TextStyle(color: textPrimary, fontWeight: FontWeight.w600, fontSize: 20),
          titleMedium: const TextStyle(color: textPrimary, fontWeight: FontWeight.w500, fontSize: 16),
          bodyLarge: const TextStyle(color: textPrimary, fontSize: 16, height: 1.5),
          bodyMedium: const TextStyle(color: textSecondary, fontSize: 14, height: 1.4),
          labelSmall: const TextStyle(color: textMuted, fontSize: 11),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.5,
        ),
        iconTheme: IconThemeData(color: primary),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0xFF2C2A3E), width: 1.5),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.black,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 16,
            letterSpacing: 0.5,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primary,
          side: const BorderSide(color: primary, width: 1.5),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: primary,
        inactiveTrackColor: surfaceLight,
        thumbColor: primary,
        overlayColor: primary.withOpacity(0.2),
      ),
      dividerTheme: const DividerThemeData(
        color: Color(0xFF2A283C),
        thickness: 1,
      ),
    );
  }

  // Premium glassmorphic background decoration
  static BoxDecoration premiumGradients(BuildContext context) {
    return const BoxDecoration(
      gradient: RadialGradient(
        center: Alignment(-0.8, -0.6),
        radius: 1.2,
        colors: [
          Color(0xFF18122B), // Very deep purple
          Color(0xFF0F0E17), // Theme background
        ],
      ),
    );
  }

  // Glass card decoration helper
  static BoxDecoration glassCardDecoration({Color? borderAccent}) {
    return BoxDecoration(
      color: surface.withOpacity(0.75),
      borderRadius: BorderRadius.circular(24),
      border: Border.all(
        color: borderAccent ?? const Color(0xFF2E2C44),
        width: 1.5,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.3),
          blurRadius: 15,
          offset: const Offset(0, 8),
        ),
      ],
    );
  }
}
