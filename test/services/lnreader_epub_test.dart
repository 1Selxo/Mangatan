import 'dart:ffi';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/eval/lnreader/http.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/download.dart';
import 'package:mangayomi/models/epub_book_progress.dart';
import 'package:mangayomi/models/history.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/repositories/db.dart';
import 'package:mangayomi/services/epub_chapter_metadata.dart';
import 'package:mangayomi/services/get_html_content.dart';
import 'package:mangayomi/services/lnreader_epub.dart';
import 'package:mangayomi/services/sync/chimahon_local_chapter_overlay_service.dart';
import 'package:mangayomi/src/rust/api/epub.dart';

import '../test_utils/isar_library.dart';

void main() {
  late Directory root;
  late Directory books;
  late Manga manga;
  final download = (
    url: Uri.parse('https://books.test/download/1'),
    headers: {'Referer': 'https://books.test/'},
  );
  const bytes = [0x50, 0x4b, 3, 4, 1, 2, 3];
  final book = EpubNovel(
    name: '本',
    author: '作者',
    summary: 'Summary',
    language: 'ja',
    chapters: [
      for (var i = 0; i < 3; i++)
        EpubChapter(
          name: 'Part $i',
          content: '<p>本文</p>',
          path: 'part$i.xhtml',
          href: 'part$i.xhtml',
          spineIndex: i,
          isLinear: true,
          isNavigationEntry: i != 1,
        ),
    ],
    images: const [],
    stylesheets: const [],
  );

  setUpAll(() async {
    await Isar.initializeIsarCore(
      libraries: {Abi.current(): await isarTestLibraryPath()},
    );
  });

  setUp(() async {
    root = await Directory.systemTemp.createTemp('lnreader_epub');
    books = Directory('${root.path}/books');
    isar = await Isar.open(
      [
        MangaSchema,
        ChapterSchema,
        EpubBookProgressSchema,
        DownloadSchema,
        HistorySchema,
      ],
      directory: root.path,
      name: 'books_${root.path.hashCode}',
    );
    manga = Manga(
      source: 'Books',
      sourceId: 7,
      name: 'Original title',
      link: '/book/1',
      lang: 'all',
      author: '作者',
      artist: '',
      genre: [],
      imageUrl: 'https://books.test/cover.jpg',
      status: Status.unknown,
      description: '',
      itemType: ItemType.novel,
    );
    isar.writeTxnSync(() => isar.mangas.putSync(manga));
  });

  tearDown(() async {
    await isar.close(deleteFromDisk: true);
    await root.delete(recursive: true);
  });

  Future<void> importBook({
    http.Response? response,
    EpubBookLoader? loadBook,
  }) => importLnReaderEpub(
    manga: manga,
    directory: books,
    download: download,
    client: MockClient((request) async {
      expect(request.url, download.url);
      expect(request.headers['Referer'], download.headers['Referer']);
      return response ?? http.Response.bytes(bytes, 200);
    }),
    cache: EpubDocumentCache(
      loader:
          loadBook ??
          (path) async {
            expect(await File(path).readAsBytes(), bytes);
            return book;
          },
    ),
  );

  test(
    'links only TOC entries to the existing title and keeps one EPUB',
    () async {
      await importBook();
      final saved = isar.mangas.where().findAllSync().single;
      expect(saved.id, manga.id);
      expect(saved.link, manga.link);
      expect(saved.name, manga.name);
      expect(saved.sourceId, manga.sourceId);
      expect(saved.description, book.summary);
      expect(saved.favorite, isFalse);
      expect(saved.hasLocalChapterOverlay, isTrue);
      expect(saved.isLocalArchive, isFalse);
      saved.chapters.loadSync();
      final rows = saved.chapters.toList()
        ..sort((a, b) => a.id!.compareTo(b.id!));
      expect(rows.map((c) => c.name), ['Part 0', 'Part 2']);
      expect(rows.map((c) => c.chapterNumber), [1, 2]);
      expect(rows.map(epubChapterSpineIndex), [0, 2]);
      expect(rows.every(isEpubNavigationChapter), isTrue);
      final file = books.listSync().single;
      expect(rows.every((c) => c.archivePath == file.path), isTrue);
      final progress = isar.epubBookProgress.where().findAllSync().single;
      expect(progress.mangaId, manga.id);
      expect(progress.archivePath, file.path);
      expect(progress.lang, book.language);
      await expectLater(importBook(), throwsStateError);
      expect(books.listSync().single.path, file.path);
      expect(isar.chapters.countSync(), 2);

      for (final row in rows) {
        await const ChimahonLocalChapterOverlayService().deleteSelected(
          database: isar,
          manga: saved,
          selectedChapters: [row],
        );
        expect(file.existsSync(), row == rows.first);
      }
      expect(isar.epubBookProgress.countSync(), 0);
      expect(isar.mangas.getSync(manga.id!)!.hasLocalChapterOverlay, isFalse);
      await importBook();
      expect(isar.chapters.countSync(), 2);
    },
  );

  test(
    'rejects error pages and broken books without leaving a partial import',
    () async {
      for (final status in [403, 200]) {
        await expectLater(
          importBook(response: http.Response('<html>Sign in</html>', status)),
          status == 403
              ? throwsA(isA<LNReaderHttpException>())
              : throwsFormatException,
        );
      }
      await expectLater(
        importBook(
          loadBook: (_) async => throw const FormatException('Invalid ZIP'),
        ),
        throwsFormatException,
      );
      await expectLater(
        importBook(
          loadBook: (_) async => const EpubNovel(
            name: 'No content',
            chapters: [],
            images: [],
            stylesheets: [],
          ),
        ),
        throwsFormatException,
      );
      expect(books.listSync(), isEmpty);
      expect(isar.chapters.countSync(), 0);
      expect(isar.epubBookProgress.countSync(), 0);
      expect(isar.mangas.getSync(manga.id!)!.hasLocalChapterOverlay, isFalse);
    },
  );

  test('does not attach a late download to a migrated title', () async {
    await expectLater(
      importBook(
        loadBook: (_) async {
          isar.writeTxnSync(() {
            final saved = isar.mangas.getSync(manga.id!)!;
            isar.mangas.putSync(saved..link = '/different');
          });
          return book;
        },
      ),
      throwsStateError,
    );
    expect(books.listSync(), isEmpty);
    expect(isar.chapters.countSync(), 0);
    expect(isar.mangas.getSync(manga.id!)!.link, '/different');
  });
}
