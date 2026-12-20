import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoPageTransitionsBuilder;
import 'package:material_ui/material_ui.dart';

import 'page_transitions.dart';
import 'tokens.dart';

/// The sub-theme settings both brightnesses share.
///
/// Shapes come from [ShioriShape], so every Material dialog, sheet, card,
/// menu and field in the app takes Shiori's radii without its screen being
/// touched. Tinting the surfaces changes colour only, never shape.
const _subThemes = FlexSubThemesData(
  blendOnLevel: 10,
  thinBorderWidth: 2.0,
  unselectedToggleIsColored: false,
  inputDecoratorRadius: ShioriShape.card,
  chipRadius: ShioriSpace.s8,
  cardRadius: ShioriShape.card,
  popupMenuRadius: ShioriShape.card,
  menuRadius: ShioriShape.card,
  tooltipRadius: ShioriShape.badge,
  snackBarRadius: ShioriShape.card,
  dialogRadius: ShioriShape.sheet,
  datePickerDialogRadius: ShioriShape.sheet,
  timePickerDialogRadius: ShioriShape.sheet,
  bottomSheetRadius: ShioriShape.sheet,
);

/// Builds the app's theme for one brightness.
///
/// Use the complete Material [palette] when available. Legacy palettes
/// provide [colors] for the accents and use neutral surfaces. Opting into
/// tinted surfaces derives the surfaces from the accents in either case.
///
/// Either way the theme carries [ShioriTokens], so `context.shiori` always
/// works. The font is set to [fontFamily] if provided, otherwise
/// [shioriFontFamily].
ThemeData buildShioriTheme({
  required Brightness brightness,
  required FlexSchemeColor colors,
  ColorScheme? palette,
  required bool tintSurfaces,
  required int blendLevel,
  required ShioriDensity density,
  bool pureBlack = false,
  String? fontFamily,
  List<String>? fontFamilyFallback,
}) {
  final resolvedFontFamily = fontFamily ?? shioriFontFamily;
  final light = brightness == Brightness.light;
  final pure = !light && pureBlack;

  if (tintSurfaces) {
    final theme = light
        ? FlexThemeData.light(
            colors: colors,
            surfaceMode: FlexSurfaceMode.highScaffoldLevelSurface,
            blendLevel: blendLevel,
            appBarOpacity: 0.00,
            subThemesData: _subThemes,
            useMaterial3ErrorColors: true,
            visualDensity: FlexColorScheme.comfortablePlatformDensity,
            useMaterial3: true,
            fontFamily: resolvedFontFamily,
          )
        : FlexThemeData.dark(
            colors: colors,
            surfaceMode: FlexSurfaceMode.level,
            // Pure black means pure black: a blend chosen beforehand would
            // otherwise go on tinting every surface that is not the
            // scaffold. The stored level is left alone, so turning pure
            // black off restores it.
            blendLevel: pure ? 0 : blendLevel,
            appBarOpacity: 0.00,
            darkIsTrueBlack: pure,
            subThemesData: _subThemes,
            useMaterial3ErrorColors: true,
            visualDensity: FlexColorScheme.comfortablePlatformDensity,
            useMaterial3: true,
            fontFamily: resolvedFontFamily,
          );
    return _withTokens(theme, density, resolvedFontFamily, fontFamilyFallback);
  }

  final neutrals = ShioriNeutrals.of(brightness, pureBlack: pure);
  // The palette's full Material 3 scheme, so primary, secondary, tertiary
  // and their containers are exactly what the palette produces; only the
  // surface roles are swapped for the neutral ramp.
  late final paletteScheme = light
      ? FlexColorScheme.light(
          colors: colors,
          useMaterial3: true,
          useMaterial3ErrorColors: true,
        ).toScheme
      : FlexColorScheme.dark(
          colors: colors,
          useMaterial3: true,
          useMaterial3ErrorColors: true,
        ).toScheme;
  final scheme = palette == null
      ? neutrals.applyTo(paletteScheme)
      : pure
      ? palette.copyWith(
          surface: Colors.black,
          onSurface: Colors.white,
          surfaceContainerLowest: const Color(0xFF0C0C0C),
          surfaceContainerLow: const Color(0xFF0C0C0C),
          surfaceContainer: const Color(0xFF0C0C0C),
          surfaceContainerHigh: const Color(0xFF131313),
          surfaceContainerHighest: const Color(0xFF1B1B1B),
        )
      : palette;

  final theme = light
      ? FlexThemeData.light(
          colorScheme: scheme,
          blendLevel: 0,
          scaffoldBackground: scheme.surface,
          appBarOpacity: 0.00,
          subThemesData: _subThemes,
          useMaterial3ErrorColors: true,
          visualDensity: FlexColorScheme.comfortablePlatformDensity,
          useMaterial3: true,
          fontFamily: resolvedFontFamily,
        )
      : FlexThemeData.dark(
          colorScheme: scheme,
          blendLevel: 0,
          scaffoldBackground: scheme.surface,
          appBarOpacity: 0.00,
          subThemesData: _subThemes,
          useMaterial3ErrorColors: true,
          visualDensity: FlexColorScheme.comfortablePlatformDensity,
          useMaterial3: true,
          fontFamily: resolvedFontFamily,
        );
  // FlexColorScheme infers some on-colors from brightness. Keep the port's
  // explicit foregrounds for badges, buttons and navigation indicators.
  return _withTokens(
    palette == null ? theme : theme.copyWith(colorScheme: scheme),
    density,
    resolvedFontFamily,
    fontFamilyFallback,
  );
}

ThemeData _withTokens(
  ThemeData theme,
  ShioriDensity density,
  String fontFamily,
  List<String>? fontFamilyFallback,
) {
  final colors = ShioriColors.fromScheme(
    theme.colorScheme,
    ground: theme.scaffoldBackgroundColor,
  );
  final tokens = ShioriTokens(
    color: colors,
    density: density,
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
  );
  final text = tokens.text;
  final scheme = theme.colorScheme;
  final label = text.meta.copyWith(overflow: TextOverflow.ellipsis);
  return theme.copyWith(
    textTheme: _materialTextTheme(theme.textTheme, text),
    dividerColor: scheme.outlineVariant,
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, thickness: 1),
    appBarTheme: theme.appBarTheme.copyWith(
      centerTitle: false,
      titleSpacing: 16,
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: scheme.primary,
      titleTextStyle: text.screenTitle.copyWith(color: colors.fg),
      elevation: 0,
      scrolledUnderElevation: 3,
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 80,
      backgroundColor: scheme.surfaceContainer,
      indicatorColor: scheme.secondaryContainer,
      indicatorShape: const StadiumBorder(),
      elevation: 0,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? label.copyWith(color: colors.fg, fontWeight: FontWeight.w600)
            : label.copyWith(color: colors.fgMuted),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 24,
          color: states.contains(WidgetState.selected)
              ? scheme.onSecondaryContainer
              : colors.fgMuted,
        ),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: scheme.surfaceContainer,
      indicatorShape: const StadiumBorder(),
      indicatorColor: scheme.secondaryContainer,
      selectedLabelTextStyle: label.copyWith(
        color: colors.fg,
        fontWeight: FontWeight.w600,
      ),
      unselectedLabelTextStyle: label.copyWith(color: colors.fgMuted),
      selectedIconTheme: IconThemeData(color: scheme.onSecondaryContainer),
      unselectedIconTheme: IconThemeData(color: colors.fgMuted),
    ),
    // Keep platform back gestures on iOS and macOS.
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: ShioriPageTransitionsBuilder(),
        TargetPlatform.fuchsia: ShioriPageTransitionsBuilder(),
        TargetPlatform.linux: ShioriPageTransitionsBuilder(),
        TargetPlatform.windows: ShioriPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
      },
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primaryContainer,
      foregroundColor: scheme.onPrimaryContainer,
      extendedTextStyle: text.row,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 3,
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: colors.accentInk,
      unselectedLabelColor: colors.fgMuted,
      labelStyle: text.row,
      unselectedLabelStyle: text.row,
      indicatorSize: TabBarIndicatorSize.label,
      dividerColor: scheme.outlineVariant,
      indicator: UnderlineTabIndicator(
        borderSide: BorderSide(width: 3, color: colors.accentInk),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
      ),
    ),
    listTileTheme: ListTileThemeData(
      titleTextStyle: text.body.copyWith(color: colors.fg),
      subtitleTextStyle: text.row.copyWith(
        color: colors.fgMuted,
        fontWeight: FontWeight.w400,
      ),
      leadingAndTrailingTextStyle: text.meta.copyWith(color: colors.fgMuted),
      iconColor: colors.fgMuted,
      selectedColor: colors.accentInk,
      selectedTileColor: scheme.secondaryContainer,
      minTileHeight: density.rowHeight,
      minLeadingWidth: 24,
      horizontalTitleGap: ShioriSpace.s16,
      contentPadding: const EdgeInsets.symmetric(horizontal: ShioriSpace.s16),
    ),
    extensions: [...theme.extensions.values, tokens],
  );
}

/// Material's text roles mapped onto Shiori's scale, so a widget that still
/// asks for `titleMedium` or `bodySmall` gets a Shiori size and weight. Only
/// size, weight, height and tracking move; colour stays the theme's.
TextTheme _materialTextTheme(TextTheme base, ShioriType t) {
  TextStyle? onto(TextStyle? style, TextStyle role, {FontWeight? weight}) =>
      style?.copyWith(
        fontSize: role.fontSize,
        fontWeight: weight ?? role.fontWeight,
        height: role.height,
        letterSpacing: role.letterSpacing,
      );
  return base.copyWith(
    headlineSmall: onto(base.headlineSmall, t.seriesTitle),
    titleLarge: onto(base.titleLarge, t.screenTitle),
    titleMedium: onto(base.titleMedium, t.section),
    titleSmall: onto(base.titleSmall, t.row),
    bodyLarge: onto(base.bodyLarge, t.body),
    bodyMedium: onto(base.bodyMedium, t.row, weight: FontWeight.w400),
    bodySmall: onto(base.bodySmall, t.meta, weight: FontWeight.w400),
    labelLarge: onto(base.labelLarge, t.row),
    labelMedium: onto(base.labelMedium, t.meta),
    labelSmall: onto(base.labelSmall, t.badge, weight: FontWeight.w600),
  );
}
