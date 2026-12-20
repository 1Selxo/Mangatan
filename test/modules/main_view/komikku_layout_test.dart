import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/modules/more/settings/appearance/komikku_palettes.dart';
import 'package:mangayomi/modules/widgets/bottom_text_widget.dart';
import 'package:mangayomi/modules/widgets/gridview_widget.dart';
import 'package:mangayomi/modules/more/settings/appearance/theme_catalog.dart';
import 'package:mangayomi/utils/app_font_fallback.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

ThemeData _theme(
  Brightness brightness,
  ShioriDensity density, {
  bool pureBlack = false,
  bool tint = false,
}) {
  final palette = ThemeAA.paletteAt(ThemeAA.defaultIndex)!;
  final accents = ThemeAA.schemes[ThemeAA.defaultIndex];
  final dark = brightness == Brightness.dark;
  return buildShioriTheme(
    brightness: brightness,
    palette: dark ? palette.dark : palette.light,
    colors: dark ? accents.dark : accents.light,
    density: density,
    tintSurfaces: tint,
    blendLevel: 16,
    pureBlack: pureBlack,
    fontFamilyFallback: appFontFamilyFallback,
  );
}

void main() {
  test(
    'picker exposes each palette once and retains saved FlexColor choices',
    () {
      final ids = ThemeAA.pickerOrder;
      expect(ids.first, ThemeAA.defaultIndex);
      expect(ids.toSet(), {
        for (var index = 0; index < ThemeAA.schemes.length; index++) index,
      });
      expect(ids.length, ThemeAA.schemes.length);
      for (final (i, palette) in komikkuPalettes.indexed) {
        final id = ids[i];
        expect(ThemeAA.paletteAt(id), palette);
        expect(ThemeAA.schemes[id].name, palette.name);
        expect(ThemeAA.schemes[id].dark.secondary, palette.dark.secondary);
        expect(ThemeAA.schemes[id].light.tertiary, palette.light.tertiary);
      }
      for (final (i, scheme) in FlexColor.schemesList.indexed) {
        if (i == ThemeAA.defaultIndex) {
          expect(ThemeAA.schemes, contains(scheme));
        } else {
          expect(ThemeAA.schemes[i], scheme);
        }
      }
    },
  );

  for (final density in ShioriDensity.values) {
    for (final brightness in Brightness.values) {
      test(
        '${density.name} uses the ${brightness.name} navigation and badge roles',
        () {
          final theme = _theme(brightness, density);
          final tokens = theme.extension<ShioriTokens>()!;
          final c = theme.colorScheme;
          expect(
            c.primary,
            brightness == Brightness.dark
                ? const Color(0xFFB0C6FF)
                : const Color(0xFF0058CA),
          );
          expect(theme.scaffoldBackgroundColor, c.surface);
          expect(
            theme.listTileTheme.subtitleTextStyle?.fontFamilyFallback,
            contains('MangatanCJK'),
          );
          expect(tokens.text.card.fontFamilyFallback, contains('MangatanCJK'));
          expect(theme.navigationBarTheme.backgroundColor, c.surfaceContainer);
          expect(theme.navigationRailTheme.backgroundColor, c.surfaceContainer);
          expect(theme.navigationBarTheme.indicatorColor, c.secondaryContainer);
          expect(
            theme.navigationRailTheme.indicatorColor,
            c.secondaryContainer,
          );
          expect(
            theme.floatingActionButtonTheme.backgroundColor,
            c.primaryContainer,
          );
          expect(tokens.color.unread.background, c.secondary);
          expect(tokens.color.downloaded.background, c.tertiary);
          expect(tokens.color.downloaded.foreground, c.onTertiary);
        },
      );
    }
  }

  test('OLED and tinted surfaces remain independent appearance choices', () {
    const dark = Brightness.dark;
    const density = ShioriDensity.desktop;
    expect(
      _theme(dark, density, pureBlack: true).scaffoldBackgroundColor,
      Colors.black,
    );
    expect(
      _theme(dark, density, tint: true).scaffoldBackgroundColor,
      isNot(_theme(dark, density).scaffoldBackgroundColor),
    );
    expect(
      _theme(
        dark,
        density,
        tint: true,
        pureBlack: true,
      ).scaffoldBackgroundColor,
      Colors.black,
    );
  });

  testWidgets(
    'covers adapt to the available pane and clear the resume action',
    (tester) async {
      const title = 'A rather long title with a subtitle';
      const buttonKey = Key('resume');
      Future<void> check(double width, int columns, {int? fixed}) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: _theme(Brightness.light, ShioriDensity.phone),
            home: Scaffold(
              body: SizedBox(
                width: width,
                child: GridViewWidget(
                  gridSize: fixed,
                  itemCount: 6,
                  itemBuilder: (_, i) => Stack(
                    children: [
                      BottomTextWidget(
                        text: i == 0 ? title : 'Book $i',
                        trailing: i == 0
                            ? const SizedBox.square(
                                key: buttonKey,
                                dimension: 28,
                              )
                            : null,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        final grid = tester.widget<GridView>(find.byType(GridView));
        final delegate =
            grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
        expect(delegate.crossAxisCount, columns);
        expect(delegate.childAspectRatio, closeTo(2 / 3, 0.001));
        final label = tester.getRect(find.text(title));
        final button = tester.getRect(find.byKey(buttonKey));
        expect(label.right, lessThan(button.left));
        expect(tester.takeException(), isNull);
      }

      await check(320, 2);
      await check(412, 3);
      await check(800, 5);
      await check(800, 4, fixed: 4);
    },
  );
}
