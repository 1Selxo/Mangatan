import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/eval/model/m_pages.dart';
import 'package:mangayomi/main.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/modules/manga/widgets/manga_image_card_widget.dart';
import 'package:mangayomi/repositories/manga_repository.dart';
import 'package:mangayomi/services/local_source_browser.dart';

import '../../test_utils/isar_library.dart';

void main() {
  late Directory dir;

  setUpAll(() async {
    await Isar.initializeIsarCore(
      libraries: {Abi.current(): await isarTestLibraryPath()},
    );
  });

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('resolve_browsed_manga');
    isar = await Isar.open(
      [MangaSchema, ChapterSchema],
      directory: dir.path,
      name: 'resolve_browsed_${dir.path.hashCode}',
    );
  });

  tearDown(() async {
    await isar.close(deleteFromDisk: true);
    await dir.delete(recursive: true);
  });

  Manga browsed(
    String source,
    int? sourceId, {
    String name = 'Re:Zero',
    String? link = 'https://example.test/series',
  }) => Manga(
    name: name,
    source: source,
    sourceId: sourceId,
    lang: 'all',
    link: link,
    imageUrl: '',
    genre: const [],
    author: '',
    artist: '',
    status: Status.unknown,
    description: '',
    itemType: ItemType.anime,
  );

  test(
    'local browse opens the selected EPUB even when titles collide',
    () async {
      Manga local(String folder, ItemType type) =>
          browsed('local', null, name: '同名', link: '/books/$folder')
            ..lang = ''
            ..itemType = type
            ..isLocalArchive = true;
      final comic = local('comic', ItemType.manga);
      final first = local('one', ItemType.novel);
      final second = local('two', ItemType.novel)
        ..favorite = true
        ..dateAdded = 42;
      final other = local('three', ItemType.novel)..name = '  A  ';
      final legacy = browsed(
        'legacy',
        null,
        name: '旧名',
        link: r'D:\Mangayomi\local\book',
      )..itemType = ItemType.novel;
      final remote = browsed('remote', 11, name: '同名')
        ..itemType = ItemType.novel;
      await isar.writeTxn(
        () => isar.mangas.putAll([comic, first, second, other, legacy, remote]),
      );
      final popular = await loadLocalSourcePage(
        isar,
        itemType: ItemType.novel,
        page: 1,
      );
      expect(popular.list.map((item) => item.name), ['A', '同名', '同名', '旧名']);
      expect(
        popular.list.cast<LocalSourceEntry>().map((item) => item.mangaId),
        [other.id, first.id, second.id, legacy.id],
      );
      final latest = await loadLocalSourcePage(
        isar,
        latest: true,
        itemType: ItemType.novel,
        page: 1,
      );
      expect(latest.hasNextPage, isFalse);
      expect(latest.list.cast<LocalSourceEntry>().map((item) => item.mangaId), [
        second.id,
        legacy.id,
        other.id,
        first.id,
      ]);
      final matches = await loadLocalSourcePage(
        isar,
        itemType: ItemType.novel,
        page: 1,
        query: '同名',
      );
      expect(matches.list, hasLength(2));
      final picked = matches.list.last;
      final stored = await resolveLocalSourceEntry(
        isar,
        picked,
        ItemType.novel,
      );
      expect(stored?.link, '/books/two');
      expect(stored?.favorite, isTrue);
      expect(
        await resolveLocalSourceEntry(isar, picked, ItemType.manga),
        isNull,
      );
      final watched = await mangaRepository
          .watchBySourceAndLang('local', '', ItemType.novel)
          .first;
      expect(
        watched.map((row) => row.id),
        unorderedEquals([first.id, second.id, other.id, legacy.id]),
      );
      await isar.writeTxn(() => isar.mangas.delete(second.id!));
      expect(
        await resolveLocalSourceEntry(isar, picked, ItemType.novel),
        isNull,
      );
      expect(await isar.mangas.count(), 5);
    },
  );

  test(
    'local latest pagination terminates after the last stored row',
    () async {
      final rows = List.generate(
        localSourcePageSize + 1,
        (i) =>
            browsed('local', null, name: '同名', link: '/books/$i')
              ..dateAdded = 1,
      );
      await isar.writeTxn(() => isar.mangas.putAll(rows));
      Future<MPages> load(int page) => loadLocalSourcePage(
        isar,
        latest: true,
        itemType: ItemType.anime,
        page: page,
      );
      final first = await load(1);
      final last = await load(2);
      expect(first.hasNextPage, isTrue);
      expect(last.hasNextPage, isFalse);
      expect(last.list, hasLength(1));
      expect(
        [
          ...first.list,
          ...last.list,
        ].cast<LocalSourceEntry>().map((e) => e.mangaId),
        rows.reversed.map((e) => e.id),
      );
    },
  );

  test(
    'a matching source, link and title can belong to different media',
    () async {
      final anime = await resolveBrowsedMangaId(browsed('Source', 7), 'all', 7);
      final novel = await resolveBrowsedMangaId(
        browsed('Source', 7)..itemType = ItemType.novel,
        'all',
        7,
      );
      expect(novel, isNot(anime));
    },
  );

  test('a renamed source reuses the stored entry', () async {
    // Jellyfin names its sources after a custom label that is not always
    // applied yet, so the same source can be browsed under two names.
    final stored = await resolveBrowsedMangaId(
      browsed('Jellyfin (Anime)', 7),
      'all',
      7,
    );

    final again = await resolveBrowsedMangaId(
      browsed('Jellyfin (1)', 7),
      'all',
      7,
    );

    expect(again, stored);
    expect(await isar.mangas.count(), 1);
  });

  test('the same title from another source stays separate', () async {
    final first = await resolveBrowsedMangaId(browsed('Source A', 7), 'all', 7);
    final second = await resolveBrowsedMangaId(
      browsed('Source B', 8),
      'all',
      8,
    );

    expect(second, isNot(first));
    expect(await isar.mangas.count(), 2);
  });

  test('same-named seasons of different series stay separate', () async {
    // Jellyfin titles every season "Season 1"; only the URL tells them apart.
    final honzuki = await resolveBrowsedMangaId(
      browsed('Jellyfin', 7, name: 'Season 1', link: '/honzuki#season'),
      'all',
      7,
    );
    final frieren = await resolveBrowsedMangaId(
      browsed('Jellyfin', 7, name: 'Season 1', link: '/frieren#season'),
      'all',
      7,
    );
    final frierenAgain = await resolveBrowsedMangaId(
      browsed('Jellyfin', 7, name: 'Season 1', link: '/frieren#season'),
      'all',
      7,
    );

    expect(frieren, isNot(honzuki));
    expect(frierenAgain, frieren);
    expect(await isar.mangas.count(), 2);
  });

  test('a stored row without a URL is still reused by title', () async {
    final legacy = await resolveBrowsedMangaId(
      browsed('Source', 7, link: null),
      'all',
      7,
    );
    final browsedAgain = await resolveBrowsedMangaId(
      browsed('Source', 7),
      'all',
      7,
    );

    expect(browsedAgain, legacy);
    expect(await isar.mangas.count(), 1);
  });
}
