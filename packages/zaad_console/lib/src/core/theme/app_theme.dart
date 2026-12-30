import 'package:flutter/material.dart';

import 'zaad_tokens.dart';

/// Console theme built from the Zaad POS tokens (primary slate, Poppins,
/// light surfaces) so the embedded console matches the POS it runs inside.
abstract final class AppTheme {
  static ThemeData light() {
    const scheme = ColorScheme.light(
      primary: ZaadTokens.primary,
      onPrimary: Colors.white,
      primaryContainer: ZaadTokens.primaryLight,
      onPrimaryContainer: ZaadTokens.primaryDark,
      secondary: ZaadTokens.primary,
      onSecondary: Colors.white,
      secondaryContainer: ZaadTokens.primaryLight,
      onSecondaryContainer: ZaadTokens.primaryDark,
      tertiary: ZaadTokens.accentBlue,
      tertiaryContainer: ZaadTokens.accentBlueBg,
      error: ZaadTokens.coral,
      onError: Colors.white,
      errorContainer: ZaadTokens.coralBg,
      onErrorContainer: Color(0xFF8A1F22),
      surface: ZaadTokens.card,
      onSurface: ZaadTokens.text,
      onSurfaceVariant: ZaadTokens.muted,
      surfaceContainerLowest: ZaadTokens.card,
      surfaceContainerLow: ZaadTokens.scaffold,
      surfaceContainer: ZaadTokens.surface,
      surfaceContainerHigh: ZaadTokens.bg,
      surfaceContainerHighest: ZaadTokens.line2,
      outline: ZaadTokens.hoverBorder,
      outlineVariant: ZaadTokens.line,
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: ZaadTokens.fontFamily,
      colorScheme: scheme,
      primaryColor: ZaadTokens.primary,
      scaffoldBackgroundColor: ZaadTokens.scaffold,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.linux: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      textTheme: const TextTheme(bodyMedium: TextStyle(color: ZaadTokens.text)),
      cardTheme: CardThemeData(
        color: ZaadTokens.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ZaadTokens.radiusMd),
          side: const BorderSide(color: ZaadTokens.line),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: ZaadTokens.primary,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          elevation: 0,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: ZaadTokens.primary,
          foregroundColor: Colors.white,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ZaadTokens.primary,
          side: const BorderSide(color: ZaadTokens.hoverBorder),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: ZaadTokens.primary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ZaadTokens.radiusSm),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: ZaadTokens.card,
        hintStyle: const TextStyle(color: ZaadTokens.hint),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: ZaadTokens.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: ZaadTokens.primary, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: ZaadTokens.card,
        indicatorColor: ZaadTokens.primaryLight,
        labelType: NavigationRailLabelType.all,
        selectedIconTheme: IconThemeData(color: ZaadTokens.primary),
        unselectedIconTheme: IconThemeData(color: ZaadTokens.muted),
        selectedLabelTextStyle: TextStyle(
          fontFamily: ZaadTokens.fontFamily,
          color: ZaadTokens.primary,
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelTextStyle: TextStyle(
          fontFamily: ZaadTokens.fontFamily,
          color: ZaadTokens.muted,
        ),
      ),
      drawerTheme: const DrawerThemeData(
        backgroundColor: ZaadTokens.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.horizontal(
            right: Radius.circular(ZaadTokens.radiusLg),
          ),
        ),
      ),
      appBarTheme: const AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: ZaadTokens.scaffold,
        foregroundColor: ZaadTokens.text,
      ),
      dividerTheme: const DividerThemeData(
        color: ZaadTokens.line,
        space: 1,
        thickness: 1,
      ),
      chipTheme: const ChipThemeData(
        backgroundColor: ZaadTokens.surface,
        selectedColor: ZaadTokens.primaryLight,
        side: BorderSide(color: ZaadTokens.line),
      ),
      dataTableTheme: const DataTableThemeData(
        headingRowColor: WidgetStatePropertyAll(ZaadTokens.primary),
        headingTextStyle: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Colors.white,
          fontFamily: ZaadTokens.fontFamily,
        ),
        dataTextStyle: TextStyle(
          fontSize: 12,
          color: ZaadTokens.text,
        ),
        dividerThickness: 1,
        headingRowHeight: 44,
      ),
      splashFactory: InkSparkle.splashFactory,
    );
  }
}
