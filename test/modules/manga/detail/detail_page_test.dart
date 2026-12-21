import 'dart:async';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/l10n/l10n_delegates.dart';
import 'package:mangayomi/main.dart' as app;
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/modules/manga/detail/manga_detail_main.dart';
import 'package:mangayomi/modules/manga/detail/providers/isar_providers.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/services/epub_chapter_metadata.dart';
import 'package:mangayomi/services/perf/perf_metrics.dart';
import 'package:mangayomi/services/update_manga_detail_providers.dart';
import 'package:shiori/shiori.dart';

import '../../../test_utils/isar_library.dart';

void main() {
  late Directory dir;
  late Isar db;
  late Manga series;
  late Manga novel;

  setUpAll(() async {
    // The fork's load-time trace leaves a timer waiting for frames.
    PerfMetrics.enabled = false;
    await Isar.initializeIsarCore(
      libraries: {Abi.current(): await isarTestLibraryPath()},
    );
    dir = await Directory.systemTemp.createTemp('mangayomi-detail-');
    db = await StorageProvider().initDB(dir.path);
    app.isar = db;
    series = Manga(
      source: 'Demo',
      author: 'Author',
      artist: '',
      genre: const ['Drama'],
      imageUrl: null,
      lang: 'en',
      link: '/series',
      name: 'Series',
      status: Status.ongoing,
      description: 'A description.',
      sourceId: null,
      favorite: true,
    );
    final source = Source(
      id: 77,
      name: 'Books',
      isAdded: true,
      typeSource: 'download',
      lang: 'all',
      itemType: ItemType.novel,
    )..sourceCodeLanguage = SourceCodeLanguage.lnreader;
    novel = Manga(
      source: source.name,
      sourceId: source.id,
      itemType: ItemType.novel,
      lang: source.lang,
      link: '/book/1',
      name: 'Book',
      author: 'Author',
      artist: '',
      genre: const [],
      imageUrl: null,
      status: Status.unknown,
      description: '',
    );
    await db.writeTxn(() async {
      final settings = await db.settings.get(227) ?? Settings();
      await db.settings.put(
        settings..chapterSwipeStartAction = ChapterSwipeAction.download.index,
      );
      await db.mangas.put(series);
      await db.sources.put(source);
      await db.mangas.put(novel);
      for (var i = 3; i >= 1; i--) {
        final chapter = Chapter(
          mangaId: series.id,
          name: 'Chapter $i',
          isRead: i == 1,
        );
        await db.chapters.put(chapter);
        chapter.manga.value = series;
        await chapter.manga.save();
      }
    });
  });

  // The detail page's deferred work may still hold a transaction, which
  // would make close() wait forever. The test process exits anyway, so only
  // the temporary folder needs removing.
  tearDownAll(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<void> openDetail(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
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
          home: home,
        ),
      ),
    );
    await pumpUpdates(tester);
  }

  // Opened straight from a fresh database, with no sort or filter saved for
  // the series (they used to be created only by tapping its card), the page
  // used to fail on a null check.
  testWidgets('opens on a fresh database and offers the next chapter', (
    tester,
  ) async {
    await openDetail(tester, MangaReaderDetail(mangaId: series.id!));
    expect(tester.takeException(), isNull);
    expect(find.text('Series'), findsWidgets);
    expect(find.textContaining('Chapter 2'), findsWidgets);
    expect(find.text('No estimate'), findsOneWidget);
    expect(find.text('Download EPUB'), findsNothing);
  });

  testWidgets('download-only novels offer an EPUB until its TOC arrives', (
    tester,
  ) async {
    final chapters = StreamController<List<Chapter>>.broadcast();
    addTearDown(chapters.close);
    await openDetail(
      tester,
      ProviderScope(
        overrides: [
          getMangaDetailStreamProvider.overrideWith(
            (ref, id) => Stream.value(novel),
          ),
          updateMangaDetailProvider.overrideWith((ref, args) async {}),
          getChaptersStreamProvider.overrideWith((ref, id) async* {
            yield const <Chapter>[];
            yield* chapters.stream;
          }),
        ],
        child: MangaReaderDetail(mangaId: novel.id!),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Book'), findsWidgets);
    expect(find.text('Download EPUB'), findsOneWidget);
    tester.view.physicalSize = const Size(1920, 1080);
    await pumpUpdates(tester);
    expect(find.text('Download EPUB'), findsOneWidget);
    expect(find.text('0 chapters'), findsNothing);

    chapters.add([
      Chapter(
        id: 99,
        mangaId: novel.id,
        name: 'Prologue',
        archivePath: '/book.epub',
        chapterNumber: 1,
        description: epubChapterMetadata(spineIndex: 0, navigationEntry: true),
      )..manga.value = novel,
    ]);
    await pumpUpdates(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Download EPUB'), findsNothing);
    expect(find.text('Prologue'), findsOneWidget);
    final row = tester.widget<Dismissible>(
      find.byKey(const ValueKey('chapter_swipe_99')),
    );
    expect(row.direction, DismissDirection.endToStart);
  });
}

Future<void> pumpUpdates(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}
