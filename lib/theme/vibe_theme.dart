import 'package:material_ui/material_ui.dart';

/// Core color tokens for VibeDeck's dark-mode neon cartoon aesthetic.
abstract final class VibeColors {
  // Deep midnight slate backgrounds
  static const Color bgDeep = Color(0xFF0D0F1A);
  static const Color bgElevated = Color(0xFF15192B);
  static const Color surfaceCard = Color(0xFF1B2038);
  static const Color surfaceLight = Color(0xFF252C4A);
  static const Color borderDark = Color(0xFF07080F);

  // Primary neon party accents
  static const Color electricCyan = Color(0xFF00F5FF);
  static const Color hotMagenta = Color(0xFFFF2E93);
  static const Color acidLime = Color(0xFF39FF14);
  static const Color warmGold = Color(0xFFFFD166);
  static const Color comingSoonViolet = Color(0xFF8B7CFF);
  static const Color neonOrange = Color(0xFFFF7A00);

  // Text & neutrals
  static const Color textPrimary = Color(0xFFF7F9FF);
  static const Color textMuted = Color(0xFF9BA4C7);
  static const Color danger = Color(0xFFFF4D6D);
}

/// Centralized Material 3 theme tuned for thick 2D cartoon borders and dark neon glow.
abstract final class VibeTheme {
  static const double cartoonBorderWidth = 3.0;
  static const double cardRadius = 22.0;

  static ThemeData get darkTheme {
    const colorScheme = ColorScheme.dark(
      primary: VibeColors.electricCyan,
      onPrimary: VibeColors.bgDeep,
      secondary: VibeColors.hotMagenta,
      onSecondary: VibeColors.textPrimary,
      tertiary: VibeColors.acidLime,
      onTertiary: VibeColors.bgDeep,
      surface: VibeColors.surfaceCard,
      onSurface: VibeColors.textPrimary,
      error: VibeColors.danger,
      onError: VibeColors.textPrimary,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: VibeColors.bgDeep,
      textTheme: const TextTheme(
        displaySmall: TextStyle(
          fontSize: 32,
          fontWeight: FontWeight.w900,
          letterSpacing: -0.5,
          color: VibeColors.textPrimary,
        ),
        headlineMedium: TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.w900,
          letterSpacing: -0.3,
          color: VibeColors.textPrimary,
        ),
        headlineSmall: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.2,
          color: VibeColors.textPrimary,
        ),
        titleLarge: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.1,
          color: VibeColors.textPrimary,
        ),
        titleMedium: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w800,
          color: VibeColors.textPrimary,
        ),
        bodyLarge: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: VibeColors.textPrimary,
        ),
        bodyMedium: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: VibeColors.textPrimary,
        ),
        labelLarge: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.6,
          color: VibeColors.textPrimary,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        foregroundColor: VibeColors.textPrimary,
        titleTextStyle: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w900,
          letterSpacing: -0.2,
          color: VibeColors.textPrimary,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: VibeColors.bgElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(
            color: VibeColors.electricCyan,
            width: cartoonBorderWidth,
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: VibeColors.surfaceLight,
        contentTextStyle: const TextStyle(
          color: VibeColors.textPrimary,
          fontWeight: FontWeight.w700,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: VibeColors.electricCyan, width: 2.5),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: VibeColors.bgDeep,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        hintStyle: const TextStyle(
          color: VibeColors.textMuted,
          fontWeight: FontWeight.w600,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(
            color: VibeColors.surfaceLight,
            width: cartoonBorderWidth,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(
            color: VibeColors.electricCyan,
            width: cartoonBorderWidth,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(
            color: VibeColors.danger,
            width: cartoonBorderWidth,
          ),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(
            color: VibeColors.danger,
            width: cartoonBorderWidth,
          ),
        ),
      ),
    );
  }
}

/// Smooth tactile page transition combining fade and subtle spring scale/slide.
class VibePageRoute<T> extends PageRouteBuilder<T> {
  VibePageRoute({required WidgetBuilder builder})
    : super(
        transitionDuration: const Duration(milliseconds: 280),
        reverseTransitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (context, animation, secondaryAnimation) =>
            builder(context),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final fade = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          final slide =
              Tween<Offset>(
                begin: const Offset(0, 0.045),
                end: Offset.zero,
              ).animate(
                CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
              );
          final scale = Tween<double>(begin: 0.965, end: 1.0).animate(
            CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
          );
          return FadeTransition(
            opacity: fade,
            child: SlideTransition(
              position: slide,
              child: ScaleTransition(scale: scale, child: child),
            ),
          );
        },
      );
}
