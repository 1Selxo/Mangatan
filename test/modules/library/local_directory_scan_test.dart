import 'dart:ffi';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/main.dart' as app;
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/epub_book_progress.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/modules/library/providers/file_scanner.dart';
import 'package:mangayomi/repositories/db_write_queue.dart';
import 'package:path/path.dart' as p;

import '../../test_utils/isar_library.dart';

void main() {
  late Directory temp;
  late Directory shelf;
  late Isar db;

  setUpAll(() async {
    await Isar.initializeIsarCore(
      libraries: {Abi.current(): await isarTestLibraryPath()},
    );
  });

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('local-library-');
    shelf = await Directory(p.join(temp.path, '本 棚')).create();
    db = app.isar = await Isar.open([
      MangaSchema,
      ChapterSchema,
      EpubBookProgressSchema,
    ], directory: temp.path);
    dbWriteQueue.reset();
  });

  tearDown(() async {
    await db.close(deleteFromDisk: true);
    await temp.delete(recursive: true);
  });

  Future<File> add(String name, String entry) =>
      File(p.join(shelf.path, name, entry)).create(recursive: true);

  test(
    'overlapping scans share writes and leave unchanged covers alone',
    () async {
      await add('日本語', '01.cbz');
      final cover = await add('日本語', 'cover.png');
      await cover.writeAsBytes([1, 2, 3, 4]);
      final metadata = await add('日本語', 'details.json');
      await metadata.writeAsString(
        '{"title":"本","genre":["School"],"author":"A"}',
      );
      await add('Series', 'video.mkv');
      await add('Series', 'metadata/readme.txt');
      await add('Series', 'video_SUBTITLES/icon.png');

      final first = scanLocalDirectory(shelf);
      final second = scanLocalDirectory(Directory(p.join(shelf.path, '.')));
      expect(second, same(first));
      await first;
      expect(await db.mangas.count(), 2);
      expect(await db.chapters.count(), 2);
      final book = (await db.mangas.filter().nameEqualTo('本').findFirst())!;
      expect(book.customCoverImage, [1, 2, 3, 4]);
      expect(book.genre, ['School']);
      expect(book.author, 'A');
      await book.chapters.load();
      expect(book.chapters.single.name, '01');
      final series = (await db.mangas
          .filter()
          .nameEqualTo('Series')
          .findFirst())!;
      expect(series.itemType, ItemType.anime);
      await db.writeTxn(() async {
        book.lastUpdate = 1;
        book.updateDisplayTitle('My title');
        series.customCoverImage = [5, 6, 7];
        series.lastUpdate = 2;
        await db.mangas.putAll([book, series]);
      });
      var bookEvents = 0;
      final watch = db.mangas
          .watchObjectLazy(book.id!)
          .listen((_) => bookEvents++);
      try {
        await scanLocalDirectory(shelf);
        expect((await db.mangas.get(book.id!))!.lastUpdate, 1);
        expect((await db.mangas.get(series.id!))!.lastUpdate, 2);
        await add('Series', 'video2.mkv');
        await scanLocalDirectory(shelf);
        expect(await db.chapters.count(), 3);
        final updated = (await db.mangas.get(series.id!))!;
        expect(updated.customCoverImage, [5, 6, 7]);
        expect(updated.lastUpdate, greaterThan(2));
        expect(bookEvents, 0);

        await cover.writeAsBytes([4, 3, 2, 1]);
        await metadata.writeAsString('{"title":"新しい本","author":"B"}');
        await scanLocalDirectory(shelf);
        final changed = (await db.mangas.get(book.id!))!;
        expect(changed.customCoverImage, [4, 3, 2, 1]);
        expect(changed.sourceTitle, '新しい本');
        expect(changed.name, 'My title');
        expect(changed.author, 'B');
        expect(changed.lastUpdate, greaterThan(1));
        expect(await db.chapters.count(), 3);
      } finally {
        await watch.cancel();
      }
    },
  );

  test(
    'same-name titles on separate shelves retain their own linked chapters',
    () async {
      await add('Shared', 'Pages/1.JPG');
      await add('Shared', 'Metadata/1.txt');
      await add('Shared', '02.cbz');
      final other = await Directory(p.join(temp.path, 'other')).create();
      await File(p.join(other.path, 'Shared', '02.cbz'))
          .create(recursive: true);
      for (final dir in [shelf, other, shelf, other]) {
        await scanLocalDirectory(dir);
      }
      expect(await db.chapters.count(), 3);
      final titles = await db.mangas.where().findAll();
      expect(titles, hasLength(2));
      for (final title in titles) {
        await title.chapters.load();
        expect(
          title.chapters.length,
          localTitleInFolder(title.link, shelf.path) ? 2 : 1,
        );
        for (final chapter in title.chapters) {
          expect(p.dirname(chapter.archivePath!), title.link);
        }
      }
    },
  );
}
