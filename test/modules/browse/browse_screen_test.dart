import 'dart:async';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/l10n/l10n_delegates.dart';
import 'package:mangayomi/main.dart' as app;
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/modules/browse/browse_screen.dart';
import 'package:mangayomi/modules/browse/extension/extension_package.dart';
import 'package:mangayomi/modules/browse/extension/extension_screen.dart';
import 'package:mangayomi/modules/browse/extension/providers/extensions_provider.dart';
import 'package:mangayomi/modules/browse/sources/sources_screen.dart';
import 'package:mangayomi/providers/reader_state_provider.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/services/fetch_item_sources.dart';
import 'package:shiori/shiori.dart';

import '../../test_utils/isar_library.dart';

void main() {
  late Directory dir;
  late Isar db;

  setUpAll(() async {
    await Isar.initializeIsarCore(
      libraries: {Abi.current(): await isarTestLibraryPath()},
    );
    dir = await Directory.systemTemp.createTemp('mangayomi-browse-');
    db = await StorageProvider().initDB(dir.path);
    app.isar = db;
    await db.writeTxn(
      () => db.sources.put(
        Source(
          id: 1,
          name: 'Demo',
          lang: 'en',
          isAdded: true,
          isActive: true,
          itemType: ItemType.manga,
        ),
      ),
    );
  });

  tearDownAll(() async {
    await db.close(deleteFromDisk: true);
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> unmountBrowse(WidgetTester tester) async {
    // Let the source and extension watches unsubscribe before Isar closes.
    await tester.pumpWidget(const SizedBox.shrink());
    await settle(tester);
  }

  testWidgets(
    'Update all survives a disappearing section and does not run twice',
    (tester) async {
      const type = ItemType.manga;
      final query = ValueNotifier('');
      addTearDown(query.dispose);
      final updates = Completer<void>();
      var started = 0;
      final packages = groupExtensionPackages([
        Source(
          id: 77,
          name: 'Sample',
          lang: 'en',
          version: '1.0',
          versionLast: '2.0',
          isAdded: true,
          isActive: true,
          itemType: type,
        ),
      ]);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            extensionPackagesProvider(type)
                .overrideWithValue(AsyncData(packages)),
            fetchItemSourcesListProvider(
              reFresh: false,
              itemType: type,
            ).overrideWith((_) async {}),
            fetchItemSourcesListProvider(
              id: 77,
              reFresh: true,
              itemType: type,
            ).overrideWith((_) {
              started++;
              return updates.future;
            }),
          ],
          child: MaterialApp(
            theme: buildShioriTheme(
              brightness: Brightness.dark,
              colors: FlexColor.schemesList[2].dark,
              tintSurfaces: false,
              blendLevel: 10,
              density: ShioriDensity.phone,
            ),
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: ValueListenableBuilder<String>(
                valueListenable: query,
                builder: (_, value, _) =>
                    ExtensionScreen(itemType: type, query: value),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final header = find.byType(ShioriSectionHeader);
      final updateAll = tester.widget<ShioriSectionHeader>(header).onAction!;
      updateAll();
      updateAll();
      await tester.pump();
      expect(started, 1);
      expect(tester.widget<ShioriSectionHeader>(header).actionBusy, isTrue);
      query.value = 'unrelated';
      await tester.pump();
      expect(header, findsNothing);
      updates.complete();
      await tester.pump();
      expect(tester.takeException(), isNull);
      query.value = '';
      await tester.pump();
      expect(tester.widget<ShioriSectionHeader>(header).actionBusy, isFalse);
      await unmountBrowse(tester);
    },
  );

  testWidgets('a swipe moves from the sources to the extensions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(
          routerConfig: GoRouter(
            routes: [
              GoRoute(path: '/', builder: (_, _) => const BrowseScreen()),
            ],
          ),
          theme: buildShioriTheme(
            brightness: Brightness.dark,
            colors: FlexColor.schemesList[2].dark,
            tintSurfaces: false,
            blendLevel: 10,
            density: ShioriDensity.phone,
          ),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await settle(tester);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(BrowseScreen)),
    )!;

    // Global Search is the app bar's icon; the field that repeated it is
    // gone.
    expect(find.byTooltip(l10n.global_search), findsOneWidget);
    expect(find.byType(SourcesScreen), findsOneWidget);

    await tester.fling(find.byType(SourcesScreen), const Offset(-300, 0), 1000);
    await settle(tester);

    expect(find.byType(ExtensionScreen), findsOneWidget);
    expect(find.byType(SourcesScreen), findsNothing);
    await unmountBrowse(tester);
  });

  testWidgets('updates media segments live when types are hidden in settings', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(
          routerConfig: GoRouter(
            routes: [
              GoRoute(path: '/', builder: (_, _) => const BrowseScreen()),
            ],
          ),
          theme: buildShioriTheme(
            brightness: Brightness.dark,
            colors: FlexColor.schemesList[2].dark,
            tintSurfaces: false,
            blendLevel: 10,
            density: ShioriDensity.phone,
          ),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await settle(tester);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(BrowseScreen)),
    );

    var segmented = tester.widget<ShioriSegmentedControl<ItemType>>(
      find.byType(ShioriSegmentedControl<ItemType>),
    );
    expect(segmented.segments.map((s) => s.value).toList(), [
      ItemType.manga,
      ItemType.anime,
      ItemType.novel,
    ]);

    // Disable Manga while BrowseScreen stays mounted.
    container.read(hideItemsStateProvider.notifier).set(['/MangaLibrary']);
    await settle(tester);

    segmented = tester.widget<ShioriSegmentedControl<ItemType>>(
      find.byType(ShioriSegmentedControl<ItemType>),
    );
    expect(segmented.segments.map((s) => s.value).toList(), [
      ItemType.anime,
      ItemType.novel,
    ]);
    expect(segmented.selected, ItemType.anime);

    // Disable Novel as well -> only Anime remains, media switch hides.
    container.read(hideItemsStateProvider.notifier).set([
      '/MangaLibrary',
      '/NovelLibrary',
    ]);
    await settle(tester);

    expect(find.byType(ShioriSegmentedControl<ItemType>), findsNothing);

    // Re-enable all types -> media switch returns with all 3 types.
    container.read(hideItemsStateProvider.notifier).set([]);
    await settle(tester);

    segmented = tester.widget<ShioriSegmentedControl<ItemType>>(
      find.byType(ShioriSegmentedControl<ItemType>),
    );
    expect(segmented.segments.map((s) => s.value).toList(), [
      ItemType.manga,
      ItemType.anime,
      ItemType.novel,
    ]);
    await unmountBrowse(tester);
  });
}
