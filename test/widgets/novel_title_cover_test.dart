import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/eval/model/m_manga.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/modules/manga/widgets/manga_image_card_widget.dart';
import 'package:mangayomi/modules/widgets/cover_view_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

void main() {
  final theme = buildShioriTheme(
    brightness: Brightness.dark,
    colors: FlexColor.schemesList[2].dark,
    tintSurfaces: false,
    blendLevel: 10,
    density: ShioriDensity.phone,
  );
  final source = Source(
    name: 'Syosetu',
    lang: 'ja',
    baseUrl: 'https://ncode.syosetu.com',
    itemType: ItemType.novel,
  )..sourceCodeLanguage = SourceCodeLanguage.lnreader;
  final book = MManga(
    name: '第一章 とても長い日本語のタイトル' * 5,
    link: '/n1111ab/',
    imageUrl: '  ',
  );
  for (final comfortable in [true, false]) {
    testWidgets(
      'title replaces absent art in grid (comfortable=$comfortable)',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: theme,
              home: Scaffold(
                body: SizedBox(
                  width: 108,
                  height: 170,
                  child: MangaImageCardWidget(
                    source: source,
                    getMangaDetail: book,
                    itemType: ItemType.novel,
                    isComfortableGrid: comfortable,
                  ),
                ),
              ),
            ),
          ),
        );
        expect(
          tester.widget<CoverViewWidget>(find.byType(CoverViewWidget)).image,
          isNull,
        );
        expect(find.byIcon(Icons.menu_book_outlined), findsOneWidget);
        expect(find.text(book.name!), findsNWidgets(comfortable ? 2 : 1));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('a coverless list row has a book icon and its title', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: theme,
          home: Scaffold(
            body: MangaImageCardListTileWidget(
              source: source,
              getMangaDetail: book,
              itemType: ItemType.novel,
            ),
          ),
        ),
      ),
    );
    expect(find.byIcon(Icons.menu_book_outlined), findsOneWidget);
    expect(find.text(book.name!), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
