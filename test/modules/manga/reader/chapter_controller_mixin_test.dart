import 'dart:ffi';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/main.dart' as app;
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/history.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/modules/reader_common/mixins/chapter_controller_mixin.dart';
import 'package:mangayomi/repositories/db_write_queue.dart';

import '../../../test_utils/isar_library.dart';

void main() {
  late Directory databaseDirectory;
  late Isar database;

  setUpAll(() async {
    await Isar.initializeIsarCore(
      libraries: {Abi.current(): await isarTestLibraryPath()},
    );
  });

  setUp(() async {
    dbWriteQueue.reset();
    databaseDirectory = await Directory.systemTemp.createTemp(
      'mangatan-reader-history-',
    );
    database = await Isar.open(
      [MangaSchema, ChapterSchema, HistorySchema],
      directory: databaseDirectory.path,
      name: 'reader_history_test',
    );
    app.isar = database;
  });

  tearDown(() async {
    await database.close(deleteFromDisk: true);
    if (await databaseDirectory.exists()) {
      await databaseDirectory.delete(recursive: true);
    }
  });

  Manga book() => Manga(
    source: 'Source',
    author: '',
    artist: '',
    genre: const [],
    imageUrl: null,
    lang: 'en',
    link: '/title',
    name: 'Title',
    status: Status.ongoing,
    description: '',
    sourceId: 1,
  );

  test(
    'reader initialization writes history in an async transaction',
    () async {
      final manga = book();
      await database.writeTxn(() => database.mangas.put(manga));
      final chapter = Chapter(
        mangaId: manga.id,
        name: 'Chapter 1',
        isRead: false,
      );
      await database.writeTxn(() => database.chapters.put(chapter));

      await _TestChapterController(chapter).setHistoryUpdate(elapsedSeconds: 7);

      final savedManga = await database.mangas.get(manga.id!);
      final history = await database.historys.where().findFirst();
      expect(savedManga?.lastRead, isPositive);
      expect(history?.mangaId, manga.id);
      expect(history?.chapterId, chapter.id);
      expect(history?.readingTimeSeconds, 7);
    },
  );
  test(
    'a normal session keeps one resume row and accumulates elapsed time',
    () async {
      final manga = book();
      final first = Chapter(mangaId: 1, name: 'First');
      final second = Chapter(mangaId: 1, name: 'Second');
      database.writeTxnSync(() {
        database.mangas.putSync(manga);
        database.chapters.putAllSync([first, second]);
      });
      await _TestChapterController(first).setHistoryUpdate(elapsedSeconds: 5);
      await _TestChapterController(second).setHistoryUpdate(elapsedSeconds: 8);
      final row = database.historys.where().findAllSync().single;
      expect(row.chapterId, second.id);
      expect(row.chapter.value?.id, second.id);
      expect(row.readingTimeSeconds, 13);
    },
  );

  test(
    'revisiting an imported chapter preserves other chapters and their time',
    () async {
      final manga = book();
      final first = Chapter(mangaId: 1, name: 'First');
      final second = Chapter(mangaId: 1, name: 'Second');
      database.writeTxnSync(() {
        database.mangas.putSync(manga);
        database.chapters.putAllSync([first, second]);
        database.historys.putAllSync([
          for (final page in [first, second])
            History(
              chapterId: page.id,
              mangaId: 1,
              itemType: ItemType.manga,
              date: '12',
              readingTimeSeconds: 10,
            ),
        ]);
      });
      await _TestChapterController(second).setHistoryUpdate(elapsedSeconds: 3);
      final rows = database.historys.where().findAllSync();
      expect(rows.map((r) => r.chapterId), [first.id, second.id]);
      expect(rows.map((r) => r.readingTimeSeconds), [10, 13]);
    },
  );

  test(
    'incognito and reused chapter IDs leave no new history or reading time',
    () async {
      final manga = book();
      final chapter = Chapter(mangaId: 1, name: 'First');
      database.writeTxnSync(() {
        database.mangas.putSync(manga);
        database.chapters.putSync(chapter);
      });
      await _TestChapterController(
        chapter,
        incognitoMode: true,
      ).setHistoryUpdate(elapsedSeconds: 3);
      database.writeTxnSync(
        () => database.chapters.putSync(
          Chapter(id: chapter.id, mangaId: 2, name: 'Other title'),
        ),
      );
      await _TestChapterController(chapter).setHistoryUpdate(elapsedSeconds: 3);
      expect(database.historys.countSync(), 0);
      expect(database.mangas.getSync(manga.id!)!.lastRead, 0);
    },
  );
}

class _TestChapterController with ChapterControllerMixin {
  _TestChapterController(this.chapter, {this.incognitoMode = false});

  @override
  final Chapter chapter;

  @override
  final bool incognitoMode;
}
