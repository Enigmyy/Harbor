import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// A lighthouse at night, or the same one by day. Steam blue for controls, lantern amber for light.
abstract final class HarborTheme {
  // Same colors as the app icon.
  static const sky = Color(0xFF08111E);
  static const sea = Color(0xFF0E2A40);
  static const steamBlue = Color(0xFF66C0F4);
  static const lantern = Color(0xFFFFC857);

  static const daySky = Color(0xFFEDF4FA);
  static const daySea = Color(0xFFBCD7EA);
  static const sun = Color(0xFFFFE6AE);

  // Sheets and dialogs sit on this. Cards are see-through so the background shows.
  static const _panel = Color(0xFF0F1C2C);
  static const _dayPanel = Color(0xFFF6F9FC);

  static ThemeData light() {
    final colors = ColorScheme.fromSeed(seedColor: const Color(0xFF1387B8))
        .copyWith(
          // Steam blue itself is too pale to read on white.
          primary: const Color(0xFF0C70A0),
          onPrimary: Colors.white,
          secondaryContainer: const Color(0xFF9CCAEB),
          onSecondaryContainer: const Color(0xFF05304A),
          errorContainer: const Color(0xFFF5DEDF),
          onErrorContainer: const Color(0xFF5E1B24),
          surface: _dayPanel,
          onSurface: const Color(0xFF0F2133),
          onSurfaceVariant: const Color(0xFF46596D),
          inverseSurface: const Color(0xFF1C4A6B),
          onInverseSurface: const Color(0xFFD6EEFF),
          // A black scrim turns the day sky muddy.
          scrim: sky,
        );
    return _harbor(
      colors,
      card: Colors.white.withValues(alpha: 0.7),
      edge: sky.withValues(alpha: 0.1),
      bar: daySky.withValues(alpha: 0.9),
      handle: const Color(0xFFB4C3D2),
    );
  }

  static ThemeData dark() {
    final colors =
        ColorScheme.fromSeed(
          seedColor: const Color(0xFF1387B8),
          brightness: Brightness.dark,
        ).copyWith(
          primary: steamBlue,
          onPrimary: const Color(0xFF062033),
          tertiary: lantern,
          onTertiary: const Color(0xFF2B1D00),
          secondaryContainer: const Color(0xFF1C4A6B),
          onSecondaryContainer: const Color(0xFFD6EEFF),
          // The stock dark red is loud against the night sky.
          errorContainer: const Color(0xFF4A1C24),
          onErrorContainer: const Color(0xFFFFDAD6),
          surface: _panel,
          onSurface: const Color(0xFFE6EEF6),
          onSurfaceVariant: const Color(0xFF9FB3C8),
          // Message bars and tooltips. The default near-white glares on this background.
          inverseSurface: const Color(0xFF1C4A6B),
          onInverseSurface: const Color(0xFFD6EEFF),
        );
    return _harbor(
      colors,
      card: Colors.white.withValues(alpha: 0.06),
      edge: Colors.white.withValues(alpha: 0.08),
      bar: sky.withValues(alpha: 0.9),
      handle: const Color(0xFF3A4E63),
    );
  }

  static ThemeData _harbor(
    ColorScheme colors, {
    required Color card,
    required Color edge,
    required Color bar,
    required Color handle,
  }) => ThemeData(
    colorScheme: colors,
    // HarborBackground paints behind every screen.
    scaffoldBackgroundColor: Colors.transparent,
    // Snappy: no ripples and no page slides. Pressed states still show.
    splashFactory: NoSplash.splashFactory,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: _NoTransition()},
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      scrolledUnderElevation: 0,
      // A clear app bar counts as dark, which would leave white status icons on the day sky.
      systemOverlayStyle: colors.brightness == Brightness.light
          ? const SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness: Brightness.dark,
            )
          : null,
    ),
    cardTheme: CardThemeData(
      color: card,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: edge),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(backgroundColor: bar),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: colors.surface,
      dragHandleColor: handle,
    ),
    dialogTheme: DialogThemeData(backgroundColor: colors.surface),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

class _NoTransition extends PageTransitionsBuilder {
  const _NoTransition();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => child;
}
