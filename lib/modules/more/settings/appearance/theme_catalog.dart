import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:material_ui/material_ui.dart' show ColorScheme;

import 'komikku_palettes.dart';

abstract final class ThemeAA {
  // Existing installs store FlexColor's list index. Keep all other choices
  // in place, and offer the original Blue delight at the end of the picker.
  static const defaultIndex = 2;
  static const _originalCount = 67;

  static FlexSchemeColor _accents(ColorScheme c) => FlexSchemeColor(
    primary: c.primary,
    primaryContainer: c.primaryContainer,
    secondary: c.secondary,
    secondaryContainer: c.secondaryContainer,
    tertiary: c.tertiary,
    tertiaryContainer: c.tertiaryContainer,
    error: c.error,
    errorContainer: c.errorContainer,
  );

  static FlexSchemeData _scheme(KomikkuPalette palette) => FlexSchemeData(
    name: palette.name,
    description: 'Komikku',
    light: _accents(palette.light),
    dark: _accents(palette.dark),
  );

  static final List<FlexSchemeData> schemes = List.unmodifiable([
    ...FlexColor.schemesList.take(defaultIndex),
    _scheme(komikkuPalettes.first),
    ...FlexColor.schemesList.take(_originalCount).skip(defaultIndex + 1),
    ...komikkuPalettes.skip(1).map(_scheme),
    FlexColor.schemesList[defaultIndex],
    ...FlexColor.schemesList.skip(_originalCount),
  ]);

  static KomikkuPalette? paletteAt(int index) {
    if (index == defaultIndex) return komikkuPalettes.first;
    final offset = index - _originalCount + 1;
    return offset > 0 && offset < komikkuPalettes.length
        ? komikkuPalettes[offset]
        : null;
  }

  static final pickerOrder = [
    defaultIndex,
    for (var i = 0; i < komikkuPalettes.length - 1; i++) _originalCount + i,
    for (var i = 0; i < schemes.length; i++)
      if (paletteAt(i) == null) i,
  ];
}
