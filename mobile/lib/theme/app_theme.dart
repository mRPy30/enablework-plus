import 'package:flutter/material.dart';

/// EnableWork+ visual tokens. The palette keeps the Philippine-flag-inspired
/// brand colors while letting Material derive accessible light/dark surfaces.
abstract final class AppColors {
  static const royalBlue = Color(0xff0038a8);
  static const crimson = Color(0xffce1126);
  static const sunYellow = Color(0xfffcd116);
  static const ink = Color(0xff14213d);
  static const mutedInk = Color(0xff526176);
  static const canvas = Color(0xfff7f9fc);
  static const success = Color(0xff16794b);
  static const warning = Color(0xff946200);
}

abstract final class AppSpacing {
  static const page = 20.0;
  static const section = 24.0;
  static const card = 16.0;
  static const compact = 12.0;
  static const control = 48.0;
}

abstract final class AppRadii {
  static const control = 16.0;
  static const panel = 20.0;
  static const sheet = 28.0;
}

abstract final class AppTypography {
  static const display = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 28,
    height: 1.15,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.4,
  );
  static const eyebrow = TextStyle(
    fontSize: 11,
    height: 1.2,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.1,
  );
}

abstract final class AppTheme {
  static ThemeData forBrightness(
    Brightness brightness, {
    bool highContrast = false,
    bool reduceMotion = false,
    bool largerControls = false,
  }) {
    final dark = brightness == Brightness.dark;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: AppColors.royalBlue,
          brightness: brightness,
          contrastLevel: highContrast ? 1 : 0,
        ).copyWith(
          primary: !dark && !highContrast ? AppColors.royalBlue : null,
          onPrimary: !dark && !highContrast ? Colors.white : null,
          primaryContainer: !dark && !highContrast
              ? const Color(0xffe7efff)
              : null,
          onPrimaryContainer: !dark && !highContrast
              ? const Color(0xff102f65)
              : null,
          secondary: dark
              ? const Color(0xffffb2b9)
              : highContrast
              ? const Color(0xff960d1c)
              : AppColors.crimson,
          onSecondary: dark ? const Color(0xff36020b) : Colors.white,
          secondaryContainer: dark
              ? const Color(0xff56121d)
              : const Color(0xffffe6e9),
          onSecondaryContainer: dark
              ? const Color(0xffffe6e9)
              : const Color(0xff711326),
          tertiary: AppColors.sunYellow,
          onTertiary: AppColors.ink,
          tertiaryContainer: dark
              ? const Color(0xff493700)
              : const Color(0xfffff3c2),
          onTertiaryContainer: dark
              ? const Color(0xfffff3c2)
              : const Color(0xff493700),
          surface: dark ? const Color(0xff111827) : Colors.white,
          // Fields and switches need a stronger edge than cards and dividers.
          outline: highContrast
              ? (dark ? const Color(0xffcecece) : const Color(0xff595959))
              : (dark ? const Color(0xffa0a0a0) : const Color(0xff777777)),
          outlineVariant: highContrast
              ? (dark ? const Color(0xffababab) : const Color(0xff8d8d8d))
              : (dark ? const Color(0xff606060) : const Color(0xffcccccc)),
          surfaceContainerLowest: dark ? const Color(0xff0b1220) : Colors.white,
          surfaceContainerLow: dark
              ? const Color(0xff172033)
              : AppColors.canvas,
          onSurface: dark ? const Color(0xfff8fafc) : AppColors.ink,
          onSurfaceVariant: dark ? const Color(0xffc7d0df) : AppColors.mutedInk,
        );
    final base = ThemeData(
      useMaterial3: true,
      fontFamily: 'Roboto',
      brightness: brightness,
      colorScheme: scheme,
      dividerColor: scheme.outlineVariant,
      dividerTheme: DividerThemeData(color: scheme.outlineVariant),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.sheet),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadii.sheet),
          ),
        ),
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
        ),
        iconColor: scheme.primary,
        textColor: scheme.onSurface,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.primaryContainer,
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        side: WidgetStateBorderSide.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return BorderSide.none;
          return BorderSide(color: scheme.outlineVariant);
        }),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        elevation: highContrast ? 0 : 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: TextStyle(color: scheme.onInverseSurface),
        actionTextColor: scheme.inversePrimary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        side: WidgetStateBorderSide.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return BorderSide.none;
          if (states.contains(WidgetState.disabled)) {
            return BorderSide(color: scheme.outlineVariant, width: 2);
          }
          final color = states.contains(WidgetState.error)
              ? scheme.error
              : states.contains(WidgetState.focused)
              ? scheme.primary
              : scheme.outline;
          return BorderSide(color: color, width: 2);
        }),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled))
            return scheme.outlineVariant;
          if (states.contains(WidgetState.selected) ||
              states.contains(WidgetState.focused))
            return null;
          return scheme.outline;
        }),
      ),
      scaffoldBackgroundColor: scheme.surfaceContainerLow,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: largerControls
          ? const VisualDensity(horizontal: 3, vertical: 4)
          : VisualDensity.standard,
      splashFactory: reduceMotion
          ? NoSplash.splashFactory
          : InkRipple.splashFactory,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
          borderSide: BorderSide(color: scheme.outline),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: highContrast ? 0 : 1,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: 'Roboto',
          color: scheme.onSurface,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: highContrast ? 0 : 1,
        shadowColor: scheme.shadow.withValues(alpha: .18),
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.panel),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, AppSpacing.control),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.control),
          ),
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          elevation: 0,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, AppSpacing.control),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.control),
          ),
          side: BorderSide(color: scheme.outlineVariant),
          elevation: 0,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, AppSpacing.control),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        indicatorColor: scheme.tertiary,
        elevation: 2,
        shadowColor: scheme.shadow.withValues(alpha: .12),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? scheme.onTertiary
                : scheme.onSurfaceVariant,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            color: states.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.onSurfaceVariant,
            fontSize: 12,
            letterSpacing: 0,
            height: 1.2,
            fontWeight: highContrast || states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
          ),
        ),
        height: 78,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
    );
    return base.copyWith(
      textTheme: base.textTheme.copyWith(
        displaySmall: AppTypography.display.copyWith(color: scheme.onSurface),
        headlineMedium: AppTypography.display.copyWith(color: scheme.onSurface),
        titleLarge: base.textTheme.titleLarge!.copyWith(
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
        ),
        titleMedium: base.textTheme.titleMedium!.copyWith(
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
        ),
        bodyLarge: base.textTheme.bodyLarge!.copyWith(
          height: 1.45,
          color: scheme.onSurface,
        ),
        bodyMedium: base.textTheme.bodyMedium!.copyWith(
          height: 1.4,
          color: scheme.onSurface,
        ),
      ),
    );
  }
}
