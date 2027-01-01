import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/models.dart';

class MatrixTheme {
  static const Color bgDark = Color(0xFF0E0D0C);
  static const Color surface = Color(0xFF191715);
  static const Color glassFill = Color(0x362B2622);
  static const Color glassBorder = Color(0x2EFFFFFF);
  static const Color accentAmber = Color(0xFFE7B98C);
  static const Color accentCoral = Color(0xFFE07A5F);
  static const Color textPrimary = Color(0xFFF6F1EA);
  static const Color textMuted = Color(0xFFA89E94);

  static const Map<String, Color> accentMap = {
    'amber': Color(0xFFE7B98C),
    'coral': Color(0xFFE07A5F),
    'emerald': Color(0xFF52D1A0),
    'cyan': Color(0xFF63D2FF),
    'violet': Color(0xFFB388FF),
    'rose': Color(0xFFFF7AA2),
  };

  static Color accentOf(MatrixSettings s) => accentMap[s.accentTheme] ?? accentAmber;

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
    'Tamil',
    'Hindi',
    'Malayalam',
    'Kannada',
    'English',
  ];

  /// Curated Music Directors, Singers & Artists grouped by language for Taste Onboarding.
  static const Map<String, List<String>> artistsByLanguage = {
    'Telugu': [
      'Anirudh Ravichander',
      'Devi Sri Prasad',
      'Thaman S',
      'M. M. Keeravani',
      'A. R. Rahman',
      'Sid Sriram',
      'Hesham Abdul Wahab',
      'G. V. Prakash Kumar',
      'Mickey J. Meyer',
      'SP Balasubrahmanyam',
      'Shreya Ghoshal',
      'Bheems Ceciroleo',
    ],
    'Tamil': [
      'Anirudh Ravichander',
      'A. R. Rahman',
      'Yuvan Shankar Raja',
      'Santhosh Narayanan',
      'Ilaiyaraaja',
      'G. V. Prakash Kumar',
      'Harris Jayaraj',
      'Sid Sriram',
      'Dhanush',
      'Sean Roldan',
      'Shreya Ghoshal',
    ],
    'Hindi': [
      'Arijit Singh',
      'A. R. Rahman',
      'Pritam',
      'Anirudh Ravichander',
      'Shreya Ghoshal',
      'Sachin-Jigar',
      'Amit Trivedi',
      'Vishal-Shekhar',
      'Jubin Nautiyal',
      'Sonu Nigam',
      'Diljit Dosanjh',
    ],
    'Malayalam': [
      'Sushin Shyam',
      'Hesham Abdul Wahab',
      'Jakes Bejoy',
      'Gopi Sundar',
      'Vineeth Sreenivasan',
      'Shreya Ghoshal',
      'K. S. Chithra',
      'Rex Vijayan',
    ],
    'Kannada': [
      'Ravi Basrur',
      'Charan Raj',
      'Ajaneesh Loknath',
      'Arjun Janya',
      'Sanjith Hegde',
      'Vijay Prakash',
      'Sonu Nigam',
    ],
    'English': [
      'The Weeknd',
      'Imagine Dragons',
      'Coldplay',
      'Taylor Swift',
      'Drake',
      'Billie Eilish',
      'Bruno Mars',
      'Adele',
      'Post Malone',
      'Ed Sheeran',
    ],
  };

  static LinearGradient backgroundGradient(MatrixSettings s) {
    if (s.themeMode == 'oled_black') {
      return const LinearGradient(
        colors: [Color(0xFF000000), Color(0xFF000000)],
      );
    }
    if (s.themeMode == 'obsidian') {
      return const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF000000), Color(0xFF0A0A0A), Color(0xFF000000)],
      );
    }
    if (s.themeMode == 'custom_gradient') {
      return LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(s.gradColor1), Color(s.gradColor2), Color(s.gradColor3)],
      );
    }
    return const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF211712), Color(0xFF131110), Color(0xFF0C0E13)],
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
