import 'dart:ffi';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/main.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/router/push_router.dart';
import 'package:mangayomi/utils/extensions/chapter_extensions.dart';

import '../../../../test_utils/isar_library.dart';

void main() {
  late Directory dir;

  setUpAll(() async {
    await Isar.initializeIsarCore(
      libraries: {Abi.current(): await isarTestLibraryPath()},
    );
  });

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('push_router');
    isar = await Isar.open(
      [MangaSchema, ChapterSchema, SourceSchema, SettingsSchema],
      directory: dir.path,
      name: 'push_router_${dir.path.hashCode}',
    );
  });

  tearDown(() async {
    await isar.close(deleteFromDisk: true);
    await dir.delete(recursive: true);
  });

  Future<void> pumpReader(
    WidgetTester tester,
    void Function(BuildContext context) open,
  ) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => TextButton(
            onPressed: () => open(context),
            child: const Text('Open'),
          ),
        ),
        GoRoute(
          path: '/mangaReaderView',
          builder: (_, state) => Text('reader ${state.extra}'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  Future<List<Chapter>> localChapters() async {
    final manga = Manga(
      name: 'Local',
      source: null,
      sourceId: null,
      lang: null,
      link: '/archive',
      imageUrl: '',
      genre: const [],
      author: '',
      artist: '',
      status: Status.unknown,
      description: '',
      isLocalArchive: true,
    );
    late List<Chapter> chapters;
    await isar.writeTxn(() async {
      await isar.settings.put(Settings());
      await isar.mangas.put(manga);
      chapters = [
        Chapter(name: 'Chapter 1', mangaId: manga.id, isRead: true),
        Chapter(name: 'Chapter 2', mangaId: manga.id, isRead: null),
      ];
      for (final chapter in chapters) {
        chapter.manga.value = manga;
        await isar.chapters.put(chapter);
        await chapter.manga.save();
      }
    });
    return chapters;
  }

  testWidgets('a deleted or orphaned chapter cannot open either reader route', (
    tester,
  ) async {
    late Chapter stale;
    late Chapter orphan;
    await tester.runAsync(() async {
      stale = (await localChapters()).first;
      orphan = Chapter(name: 'Missing', mangaId: stale.mangaId, isRead: true);
      await isar.writeTxn(() async {
        await isar.chapters.delete(stale.id!);
        await isar.chapters.put(orphan);
      });
    });
    await pumpReader(tester, (context) {
      orphan.pushToReaderView(context);
      pushMangaReaderView(context: context, chapter: stale);
      pushReplacementMangaReaderView(context: context, chapter: orphan);
      pushReplacementMangaReaderView(context: context, chapter: stale);
    });
    expect(find.text('Open'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('resume from a stale snapshot finds the next unread local row', (
    tester,
  ) async {
    late Chapter stale;
    late Chapter next;
    await tester.runAsync(() async {
      final chapters = await localChapters();
      next = chapters.last;
      stale = (await isar.chapters.get(chapters.first.id!))!
        ..lastPageRead = '42';
    });
    await pumpReader(tester, (context) => stale.pushToReaderView(context));
    expect(find.text('reader ${next.id}'), findsOneWidget);
  });

  testWidgets('an episode opens after its source was renamed', (tester) async {
    // Jellyfin names its sources after a custom label, and that label is not
    // always applied yet when the name is read. Entries browsed meanwhile keep
    // the default name, but the source ID is the same.
    late Chapter episode;
    await tester.runAsync(() async {
      await isar.writeTxn(() async {
        await isar.sources.put(
          Source(
            id: 7,
            name: 'Jellyfin (Anime)',
            lang: 'all',
            isAdded: true,
            sourceCode: 'apk',
            itemType: ItemType.anime,
          ),
        );
        final manga = Manga(
          name: 'Season 1',
          source: 'Jellyfin (1)',
          sourceId: 7,
          lang: 'all',
          link: 'https://example.test/season',
          imageUrl: '',
          genre: const [],
          author: '',
          artist: '',
          status: Status.unknown,
          description: '',
          isLocalArchive: false,
          itemType: ItemType.anime,
        );
        await isar.mangas.put(manga);
        episode = Chapter(name: 'Episode 1', url: '/episode', mangaId: manga.id)
          ..manga.value = manga;
        await isar.chapters.put(episode);
        await episode.manga.save();
      });
    });

    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => TextButton(
            onPressed: () =>
                pushMangaReaderView(context: context, chapter: episode),
            child: const Text('play'),
          ),
        ),
        GoRoute(
          path: '/animePlayerView',
          builder: (_, state) => Text('player ${state.extra}'),
        ),
      ],
    );
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));

    await tester.tap(find.text('play'));
    await tester.pumpAndSettle();

    expect(find.text('player ${episode.id}'), findsOneWidget);
  });
}
