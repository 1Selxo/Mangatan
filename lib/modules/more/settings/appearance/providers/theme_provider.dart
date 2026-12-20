import 'package:material_ui/material_ui.dart';
import 'package:mangayomi/utils/app_font_fallback.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_font_family.dart';
import 'blend_level_state_provider.dart';
import 'flex_scheme_color_state_provider.dart';
import 'pure_black_dark_mode_state_provider.dart';
import 'tint_surfaces_state_provider.dart';

import 'package:shiori/shiori.dart';
import 'package:mangayomi/utils/platform_utils.dart';

/// Material draws a focused InkWell's highlight from the ambient
/// [ThemeData.focusColor], and the default is nearly invisible on a TV
/// across a room. Tinting it with the scheme's primary makes every focusable
/// built on an InkResponse legible with a remote: popup menu buttons and
/// their items, list tiles, icon buttons.
ThemeData _platformTheme(ThemeData theme) {
  if (!isTv) {
    final colors = theme.colorScheme;
    final text = theme.textTheme;
    return theme.copyWith(
      appBarTheme: theme.appBarTheme.copyWith(
        centerTitle: false,
        titleSpacing: 16,
        titleTextStyle: text.titleLarge?.copyWith(
          color: colors.onSurface,
          fontWeight: FontWeight.w400,
        ),
        elevation: 0,
        scrolledUnderElevation: 2,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: colors.primary,
        unselectedLabelColor: colors.onSurfaceVariant,
        labelStyle: text.titleSmall,
        unselectedLabelStyle: text.titleSmall,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: colors.outlineVariant,
        indicator: UnderlineTabIndicator(
          borderSide: BorderSide(width: 3, color: colors.primary),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
        ),
      ),
      floatingActionButtonTheme: theme.floatingActionButtonTheme.copyWith(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        extendedTextStyle: text.labelLarge,
        elevation: 3,
      ),
    );
  }
  // A focused button drew only a faint focusColor overlay, which is invisible on
  // a filled button (e.g. a dialog's Add/OK) — you can't tell it is focused.
  // Add a high-contrast ring on the focused state so any button reads clearly on
  // a TV, filled or not. Buttons that carry no border otherwise (Text/Elevated/
  // Filled) get the ring only while focused.
  final ring = WidgetStateProperty.resolveWith<BorderSide?>(
    (states) => states.contains(WidgetState.focused)
        ? BorderSide(color: theme.colorScheme.onSurface, width: 2.5)
        : null,
  );
  ButtonStyle withRing(ButtonStyle? base) =>
      (base ?? const ButtonStyle()).copyWith(side: ring);
  return theme.copyWith(
    focusColor: theme.colorScheme.primary.withValues(alpha: Alphas.tvFocus),
    textButtonTheme: TextButtonThemeData(
      style: withRing(theme.textButtonTheme.style),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: withRing(theme.elevatedButtonTheme.style),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: withRing(theme.filledButtonTheme.style),
    ),
  );
}

/// The density the interface is laid out for on this device.
ShioriDensity get _density => isTv
    ? ShioriDensity.tv
    : isDesktop
    ? ShioriDensity.desktop
    : ShioriDensity.phone;

/// Provides the light theme for the app, recomputed only when the palette,
/// the blend level, the surface tint or the app font change.
final lightThemeProvider = Provider<ThemeData>((ref) {
  final schemeIndex = ref.watch(
    flexSchemeColorStateProvider.select((theme) => theme.$2),
  );
  final fontFamily = ref.watch(appFontFamilyProvider.select((t) => t.$2));
  return _platformTheme(
    // Japanese UI text falls back to a CJK font the theme's font lacks.
    applyAppFontFallback(
      buildShioriTheme(
        brightness: Brightness.light,
        colors: ThemeAA.schemes[schemeIndex].light,
        tintSurfaces: ref.watch(tintSurfacesStateProvider),
        blendLevel: ref.watch(blendLevelStateProvider).toInt(),
        density: _density,
        fontFamily: fontFamily,
      ),
    ),
  );
});

/// Provides the dark theme for the app, recomputed only when the palette,
/// the blend level, the surface tint, the pure-black toggle or the app font change.
final darkThemeProvider = Provider<ThemeData>((ref) {
  final schemeIndex = ref.watch(
    flexSchemeColorStateProvider.select((theme) => theme.$2),
  );
  final fontFamily = ref.watch(appFontFamilyProvider.select((t) => t.$2));
  return _platformTheme(
    applyAppFontFallback(
      buildShioriTheme(
        brightness: Brightness.dark,
        colors: ThemeAA.schemes[schemeIndex].dark,
        tintSurfaces: ref.watch(tintSurfacesStateProvider),
        blendLevel: ref.watch(blendLevelStateProvider).toInt(),
        density: _density,
        pureBlack: ref.watch(pureBlackDarkModeStateProvider),
        fontFamily: fontFamily,
      ),
    ),
  );
});
