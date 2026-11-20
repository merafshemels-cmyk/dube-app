import 'package:flutter/material.dart';

/// Dube design tokens.
///
/// Every value was measured from the reference design board
/// (mockups_reference.png) so the app reproduces the reference palette
/// exactly rather than a Material seed colour.
class DubeColors {
  DubeColors._();

  /// Light canvas behind everything (measured 236,243,250).
  static const canvas = Color(0xFFECF3FA);

  /// Card / surface white.
  static const surface = Color(0xFFFFFFFF);

  /// Deep navy header (measured 2,38,89).
  static const navy = Color(0xFF022659);

  /// Darker navy for gradients/headers (measured 1,26,61).
  static const navyDeep = Color(0xFF011A3D);

  /// Rounded navy balance card (measured 0,49,110).
  static const navyCard = Color(0xFF00316E);

  /// Mid blue for chips/segments (measured 0,67,144).
  static const navyMid = Color(0xFF004390);

  /// Bright interactive blue CTA (measured ~0,78-80,242).
  static const blue = Color(0xFF004FF2);

  /// Desktop brand blue requested for the professional SaaS surfaces
  /// (#0254EC). Kept as a separate token so the established mobile palette
  /// stays exactly as it was.
  static const primaryBlue = Color(0xFF0254EC);

  /// Primary text on light surfaces (measured 4,36,69).
  static const ink = Color(0xFF042445);

  /// Secondary muted text.
  static const inkSoft = Color(0xFF5B6B7E);

  /// Faint text / placeholders.
  static const inkFaint = Color(0xFF93A0B0);

  /// Subtle divider / outline (measured edge 227,234,242).
  static const outline = Color(0xFFE3EAF2);

  /// Very light blue fill for inputs / tags on canvas.
  static const fill = Color(0xFFE8EFF7);

  /// Success green (measured 3,155,82).
  static const green = Color(0xFF039B52);

  /// Deeper emerald green (measured 3,110,81).
  static const greenDeep = Color(0xFF036E51);

  /// Fresh green tint for positive chips.
  static const greenTint = Color(0xFFE4F6EC);

  /// Overdue red (measured 234,62,62).
  static const red = Color(0xFFEA3E3E);

  /// Warning orange (measured 243,153,22).
  static const orange = Color(0xFFF39916);

  /// Deeper orange (measured 238,131,36).
  static const orangeDeep = Color(0xFFEE8324);

  /// Light blue tint used behind icons in chips.
  static const blueTint = Color(0xFFE7EFFF);

  /// Light orange tint used behind offline / pending markers.
  static const orangeTint = Color(0xFFFDF1DE);

  /// White tint used on navy surfaces (measured 243,248,253).
  static const onNavy = Color(0xFFF3F8FD);

  /// Soft shadow for cards (navy-tinted).
  static const shadow = Color(0x1A0A2A55);
}

/// Spacing scale used consistently across Dube screens.
class DubeSpace {
  DubeSpace._();

  static const s2 = 2.0;
  static const s4 = 4.0;
  static const s5 = 5.0;
  static const s6 = 6.0;
  static const s8 = 8.0;
  static const s10 = 10.0;
  static const s12 = 12.0;
  static const s14 = 14.0;
  static const s16 = 16.0;
  static const s20 = 20.0;
  static const s24 = 24.0;
  static const s28 = 28.0;
  static const s32 = 32.0;
  static const s40 = 40.0;
  static const s48 = 48.0;
}

/// Dube theme: a light, navy-first design system matching the reference.
class DubeTheme {
  DubeTheme._();

  static const double radius = 14;
  static const double radiusMd = 16;
  static const double radiusLg = 20;
  static const double radiusFull = 999;

  /// Light gradient for hero headers (deep navy -> navy card).
  static const LinearGradient heroGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [DubeColors.navyDeep, DubeColors.navy, DubeColors.navyCard],
  );

  /// Gradient for the balance card.
  static const LinearGradient balanceGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [DubeColors.navyCard, DubeColors.navyMid],
  );

  /// Gradient for the primary CTA button.
  static const LinearGradient ctaGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF256AFF), DubeColors.blue],
  );

  static ThemeData light() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: DubeColors.canvas,
      fontFamily: 'Inter',
    );

    final scheme = ColorScheme.light(
      primary: DubeColors.blue,
      onPrimary: Colors.white,
      secondary: DubeColors.navyMid,
      onSecondary: Colors.white,
      surface: DubeColors.surface,
      onSurface: DubeColors.ink,
      error: DubeColors.red,
      onError: Colors.white,
    );

    return base.copyWith(
      colorScheme: scheme,
      textTheme: _textTheme(),
      appBarTheme: AppBarTheme(
        backgroundColor: DubeColors.surface,
        foregroundColor: DubeColors.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: DubeColors.ink,
        ),
        iconTheme: const IconThemeData(color: DubeColors.ink, size: 24),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: DubeColors.fill,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: DubeSpace.s16,
          vertical: DubeSpace.s16,
        ),
        hintStyle: const TextStyle(color: DubeColors.inkFaint),
        labelStyle: const TextStyle(color: DubeColors.inkSoft),
        errorStyle: const TextStyle(color: DubeColors.red),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DubeSpace.s12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DubeSpace.s12),
          borderSide: const BorderSide(color: DubeColors.blue, width: 2),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DubeSpace.s12),
          borderSide: BorderSide.none,
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DubeSpace.s12),
          borderSide: const BorderSide(color: DubeColors.red, width: 1.5),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: DubeColors.blue,
          foregroundColor: Colors.white,
          disabledBackgroundColor: DubeColors.blue.withValues(alpha: 0.4),
          minimumSize: const Size.fromHeight(54),
          elevation: 0,
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(DubeSpace.s14),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: DubeColors.navy,
          backgroundColor: Colors.white,
          minimumSize: const Size.fromHeight(54),
          side: const BorderSide(color: DubeColors.outline, width: 1.5),
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(DubeSpace.s14),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: DubeColors.blue,
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      cardTheme: CardThemeData(
        color: DubeColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DubeSpace.s14),
          side: const BorderSide(color: DubeColors.outline),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: DubeColors.surface,
        side: const BorderSide(color: DubeColors.outline),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
        ),
        labelStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: DubeColors.ink,
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: DubeColors.outline,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: DubeColors.navy,
        contentTextStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: Colors.white,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DubeSpace.s12),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: DubeColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DubeSpace.s20),
        ),
        titleTextStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: DubeColors.ink,
        ),
        contentTextStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 15,
          color: DubeColors.inkSoft,
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: DubeColors.blue,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: DubeColors.blue,
        unselectedLabelColor: DubeColors.inkSoft,
        labelStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 15,
          fontWeight: FontWeight.w500,
        ),
        indicatorColor: DubeColors.blue,
        dividerColor: Colors.transparent,
      ),
    );
  }

  static TextTheme _textTheme() {
    return const TextTheme(
      displaySmall: TextStyle(fontFamily: 'Inter', fontSize: 34, fontWeight: FontWeight.w800, color: DubeColors.ink, letterSpacing: -0.5),
      headlineMedium: TextStyle(fontFamily: 'Inter', fontSize: 26, fontWeight: FontWeight.w800, color: DubeColors.ink, letterSpacing: -0.3),
      headlineSmall: TextStyle(fontFamily: 'Inter', fontSize: 22, fontWeight: FontWeight.w700, color: DubeColors.ink),
      titleLarge: TextStyle(fontFamily: 'Inter', fontSize: 19, fontWeight: FontWeight.w700, color: DubeColors.ink),
      titleMedium: TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.w600, color: DubeColors.ink),
      titleSmall: TextStyle(fontFamily: 'Inter', fontSize: 14, fontWeight: FontWeight.w600, color: DubeColors.ink),
      bodyLarge: TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.w400, color: DubeColors.ink, height: 1.4),
      bodyMedium: TextStyle(fontFamily: 'Inter', fontSize: 14, fontWeight: FontWeight.w400, color: DubeColors.ink, height: 1.4),
      bodySmall: TextStyle(fontFamily: 'Inter', fontSize: 12, fontWeight: FontWeight.w400, color: DubeColors.inkSoft, height: 1.35),
      labelLarge: TextStyle(fontFamily: 'Inter', fontSize: 15, fontWeight: FontWeight.w600, color: DubeColors.ink),
      labelMedium: TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w500, color: DubeColors.ink),
      labelSmall: TextStyle(fontFamily: 'Inter', fontSize: 11, fontWeight: FontWeight.w600, color: DubeColors.inkSoft, letterSpacing: 0.3),
    );
  }
}