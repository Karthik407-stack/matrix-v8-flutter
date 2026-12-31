import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/models.dart';

class MatrixTheme {
  static const Color bgDark = Color(0xFF0E0D0C);
  static const Color surface = Color(0xFF191715);
  static const Color glassFill = Color(0x332B2622);
  static const Color glassBorder = Color(0x28FFFFFF);
  static const Color accentAmber = Color(0xFFE7B98C);
  static const Color accentCoral = Color(0xFFE07A5F);
  static const Color textPrimary = Color(0xFFF6F1EA);
  static const Color textMuted = Color(0xFFA89E94);

  static const List<String> eqGenrePresets = [
    'Flat',
    'Bass Boost',
    'Mass / Cinema',
    'Vocal Clear',
    'Melody / Soft',
    'Pop',
    'Rock',
    'EDM / Party',
    'Hip-Hop',
    'Classical',
    'Acoustic',
    'Late Night',
  ];

  static const List<String> languages = [
    'Telugu',
    'Hindi',
    'Tamil',
    'Malayalam',
    'Kannada',
    'English',
    'All',
  ];

  static LinearGradient backgroundGradient(MatrixSettings s) {
    if (s.themeMode == 'obsidian') {
      return const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF000000), Color(0xFF090909), Color(0xFF000000)],
      );
    }
    if (s.themeMode == 'custom_gradient') {
      return LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(s.gradColor1), Color(s.gradColor2), Color(s.gradColor3)],
      );
    }
    // Default: Warm editorial liquid-glass palette
    return const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF1E1612), Color(0xFF131110), Color(0xFF0D0E12)],
    );
  }

  static ThemeData darkTheme() {
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: bgDark,
      colorScheme: const ColorScheme.dark(
        primary: accentAmber,
        secondary: accentCoral,
        surface: surface,
      ),
      textTheme: GoogleFonts.plusJakartaSansTextTheme(base.textTheme).apply(
        bodyColor: textPrimary,
        displayColor: textPrimary,
      ),
    );
  }
}
