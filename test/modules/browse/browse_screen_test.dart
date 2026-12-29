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
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/modules/browse/browse_screen.dart';
import 'package:mangayomi/modules/browse/extension/extension_lang.dart';
import 'package:mangayomi/modules/browse/extension/extension_package.dart';
import 'package:mangayomi/modules/browse/extension/extension_screen.dart';
import 'package:mangayomi/modules/browse/extension/providers/extensions_provider.dart';
import 'package:mangayomi/modules/browse/sources/sources_screen.dart';
import 'package:mangayomi/providers/reader_state_provider.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/repositories/db_write_queue.dart';
import 'package:mangayomi/repositories/source_repository.dart';
import 'package:mangayomi/services/extension_preferences_service.dart';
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

  test(
    'last used only rewrites changed flags within the current media type',
    () async {
      dbWriteQueue.reset();
      final rows = [
        Source(id: 801, itemType: ItemType.novel, lastUsed: true),
        Source(id: 802, itemType: ItemType.novel, lastUsed: true),
        Source(id: 803, itemType: ItemType.novel),
        Source(
          id: 804,
          itemType: ItemType.novel,
          updatedAt: 42,
          sourceCode: 'unchanged',
        ),
        Source(
          id: 805,
          itemType: ItemType.anime,
          lastUsed: true,
          updatedAt: 123,
        ),
      ];
      final ids = rows.map((row) => row.id!).toList();
      await db.writeTxn(() => db.sources.putAll(rows));
      addTearDown(() => db.writeTxn(() => db.sources.deleteAll(ids)));

      await sourceRepository.markLastUsed(ItemType.novel, 803);
      final updated = await db.sources.getAll(ids);
      expect(updated.map((row) => row!.lastUsed), [
        false,
        false,
        true,
        false,
        true,
      ]);
      expect(updated[3]!.updatedAt, 42);
      expect(updated[3]!.sourceCode, 'unchanged');
      expect(updated[4]!.updatedAt, 123);
      final selected = updated[2]!..updatedAt = 99;
      await db.writeTxn(() => db.sources.put(selected));
      await sourceRepository.markLastUsed(ItemType.novel, 803);
      expect((await db.sources.get(803))!.updatedAt, 99);
      await sourceRepository.markLastUsed(ItemType.novel, null);
      expect((await db.sources.get(803))!.lastUsed, isFalse);
    },
  );

  test(
    'settings read relevant APK siblings and repository fields only',
    () async {
      Source row(int id, {String? url, ItemType type = ItemType.novel}) =>
          Source(
            id: id,
            itemType: type,
            sourceCodeUrl: url,
            repo: Repo(jsonUrl: 'repo-$id'),
          )..sourceCodeLanguage = SourceCodeLanguage.mihon;
      final rows = [
        row(810, url: 'one.apk'),
        row(811, url: 'one.apk'),
        row(812, url: 'other.apk'),
        row(813, url: 'one.apk', type: ItemType.anime),
        row(814),
        row(815, url: ''),
        Source(id: 816, itemType: ItemType.novel, sourceCodeUrl: 'one.apk'),
      ];
      final ids = rows.map((row) => row.id!).toList();
      await db.writeTxn(() => db.sources.putAll(rows));
      addTearDown(() => db.writeTxn(() => db.sources.deleteAll(ids)));

      expect(
        sourceRepository.mihonPackageCandidates(rows[0]).map((r) => r.id),
        unorderedEquals([810, 811]),
      );
      expect(
        sourceRepository.mihonPackageCandidates(rows[4]).map((r) => r.id),
        unorderedEquals([814, 815]),
      );
      final repos = await sourceRepository
          .watchRepositoriesByItemType(ItemType.novel)
          .first;
      expect(
        repos.map((r) => r?.jsonUrl),
        unorderedEquals([
          'repo-810',
          'repo-811',
          'repo-812',
          'repo-814',
          'repo-815',
          null,
        ]),
      );
    },
  );

  test(
    'late preference refreshes preserve pins and never restore an old APK',
    () async {
      dbWriteQueue.reset();
      const id = 820;
      final original = Source(id: id, sourceCode: 'apk', isAdded: true)
        ..sourceCodeLanguage = SourceCodeLanguage.mihon;
      await db.writeTxn(() => db.sources.put(original));
      addTearDown(() => db.writeTxn(() => db.sources.delete(id)));

      final stored = (await db.sources.get(id))!..isPinned = true;
      await db.writeTxn(() => db.sources.put(stored));
      Future<Source?> refresh(Source requested, {bool current = true}) =>
          applyMihonPreferenceRefresh(
            requested: requested,
            preferences: '[]',
            isCurrent: () => current,
          );
      expect(await refresh(original, current: false), isNull);
      expect((await db.sources.get(id))!.preferenceList, isNull);
      final updated = await refresh(original);
      expect(updated!.isPinned, isTrue);
      expect(updated.preferenceList, '[]');
      expect(await refresh(original), isNull);

      final replacement = (await db.sources.get(id))!
        ..sourceCode = 'updated apk';
      await db.writeTxn(() => db.sources.put(replacement));
      expect(await refresh(updated), isNull);
      expect((await db.sources.get(id))!.sourceCode, 'updated apk');
      await db.writeTxn(() => db.sources.delete(id));
      expect(await refresh(replacement), isNull);
      expect(await db.sources.get(id), isNull);
    },
  );

  test(
    'mixed-case language groups update only the selected current rows',
    () async {
      dbWriteQueue.reset();
      const type = ItemType.novel;
      final visible = [
        Source(id: 830, lang: 'en-US', itemType: type, isActive: true),
        Source(id: 831, lang: 'EN-us ', itemType: type, isActive: true),
        Source(id: 832, lang: null, itemType: type),
      ];
      final hidden = Source(id: 833, lang: 'en-us', itemType: type);
      final rows = [...visible, hidden];
      final ids = rows.map((row) => row.id!).toList();
      await db.writeTxn(() => db.sources.putAll(rows));
      addTearDown(() => db.writeTxn(() => db.sources.deleteAll(ids)));
      final changed = (await db.sources.get(830))!..sourceCode = 'new package';
      await db.writeTxn(() => db.sources.put(changed));

      final language = sourceLanguageKey(visible.first);
      final group = visible.where((row) => sourceLanguageKey(row) == language);
      expect(language, 'en-us');
      expect(group.map((row) => row.id), [830, 831]);
      expect(sourceLanguageKey(visible.last), isEmpty);
      await sourceRepository.setSourcesActive(
        type,
        false,
        ids: group.map((s) => s.id!).toSet(),
      );
      final updated = await db.sources.getAll(ids);
      expect(updated.map((row) => row!.isActive), [false, false, true, true]);
      expect(updated.first!.sourceCode, 'new package');
      await sourceRepository.setSourcesActive(type, true);
      expect(
        (await db.sources.getAll(ids)).every((s) => s!.isActive == true),
        isTrue,
      );
    },
  );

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
    'legacy source rows tolerate missing flags, names and languages',
    (tester) async {
      const type = ItemType.manga;
      final legacy = Source(
        id: 12345,
        name: null,
        lang: null,
        isPinned: null,
        lastUsed: null,
        isAdded: true,
        isActive: true,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            getSourcesStreamProvider(type)
                .overrideWith((_) => Stream.value([legacy])),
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
              body: SourcesScreen(
                itemType: type,
                tabIndex: (_) {},
                tabs: const [],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('12345'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await unmountBrowse(tester);
    },
  );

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
            ).overrideWith((_) async {
              started++;
              await updates.future;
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
