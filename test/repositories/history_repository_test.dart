import 'dart:async';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/models/changed.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/history.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/sync_preference.dart';
import 'package:mangayomi/repositories/db.dart';
import 'package:mangayomi/repositories/db_write_queue.dart';
import 'package:mangayomi/repositories/history_repository.dart';
import 'package:mangayomi/utils/activity_timestamp.dart';

import '../test_utils/isar_library.dart';

void main() {
  late Directory dir;

  setUpAll(() async {
    await Isar.initializeIsarCore(
      libraries: {Abi.current(): await isarTestLibraryPath()},
    );
  });

  setUp(() async {
    dbWriteQueue.reset();
    dir = await Directory.systemTemp.createTemp('history_repository');
    isar = await Isar.open(
      [
        HistorySchema,
        ChapterSchema,
        MangaSchema,
        ChangedPartSchema,
        SyncPreferenceSchema,
      ],
      directory: dir.path,
      name: 'history_${dir.path.hashCode}',
    );
  });

  tearDown(() async {
    await isar.close(deleteFromDisk: true);
    await dir.delete(recursive: true);
  });

  History entry(int mangaId, int chapterId) => History(
    itemType: ItemType.anime,
    chapterId: chapterId,
    mangaId: mangaId,
    date: '0',
  );

  test(
    'per-title history ignores other titles open at the same time',
    () async {
      // A season page and its series page both watch history; each must only
      // see its own entries, or the resume button follows the wrong title.
      final seasonHistory = historyRepository.watchByMangaId(1);
      final snapshots = StreamIterator(seasonHistory);
      addTearDown(snapshots.cancel);
      expect(await snapshots.moveNext(), isTrue);
      expect(snapshots.current, isEmpty);

      await isar.writeTxn(() async {
        await isar.historys.putAll([entry(1, 10), entry(2, 20)]);
      });
      expect(
        await snapshots.moveNext().timeout(const Duration(seconds: 5)),
        isTrue,
      );
      expect(snapshots.current.map((row) => row.chapterId), [10]);
    },
  );

  test(
    'resume selects the latest valid chapter, regardless of insertion order',
    () async {
      final rows = [
        entry(1, 10)..date = '9',
        entry(1, 11)..date = '120',
        entry(1, 12)..date = '20',
        entry(1, 13)..date = '201',
        entry(1, 99)..date = '303',
      ];
      isar.writeTxnSync(() {
        isar.chapters.putAllSync([
          for (final id in [10, 11, 12, 13])
            Chapter(id: id, mangaId: id == 13 ? 2 : 1, name: 'Chapter $id'),
        ]);
        isar.historys.putAllSync(rows);
      });
      expect(historyRepository.mostRecentChapter(1)?.id, 11);
      expect(historyRepository.mostRecentChapter(1, entries: rows)?.id, 11);
      expect(rows.first.chapterId, 10);
      expect(historyRepository.mostRecentChapter(2), isNull);
      expect(activityTimestamp(null, 123), 123);
      expect(activityTimestamp('bad', 456), 456);
      expect(activityTimestamp('999999999999999999', null), 0);
    },
  );

  test(
    'global resume skips deleted and reassigned rows across batches',
    () async {
      final manga = Manga(
        id: 1,
        name: 'Show',
        source: 'Local',
        sourceId: null,
        lang: 'en',
        author: '',
        artist: '',
        description: '',
        link: '',
        genre: const [],
        status: Status.unknown,
        imageUrl: '',
        itemType: ItemType.anime,
      );
      final chapter = Chapter(id: 10, mangaId: 1, name: 'Episode')
        ..manga.value = manga;
      isar.writeTxnSync(() {
        isar.mangas.putSync(manga);
        isar.chapters.putSync(chapter);
        chapter.manga.saveSync();
        isar.historys.putAllSync([
          for (var i = 0; i < 32; i++) entry(1, 100 + i)..date = '300',
          entry(2, 10)..date = '200',
          entry(1, 10)..date = '100',
        ]);
      });
      expect(historyRepository.getLatestChapter()?.id, 10);
      expect(historyRepository.getLatestChapter(ItemType.anime)?.id, 10);
      expect(historyRepository.getLatestChapter(ItemType.novel), isNull);
      final rows = await historyRepository.watchRecentChapters(limit: 34).first;
      expect(rows.nonNulls.single.id, 10);
    },
  );

  test(
    'bulk history removal queues actual remote identities only when syncing',
    () async {
      isar.writeTxnSync(() {
        isar.syncPreferences.putSync(SyncPreference(syncId: 1, syncOn: true));
        isar.historys.putAllSync([
          entry(1, 10)
            ..id = 1
            ..clientId = 201,
          entry(1, 11)
            ..id = 2
            ..clientId = 202,
          entry(1, 12)..id = 3,
          entry(1, 13)
            ..id = 4
            ..clientId = 204,
        ]);
      });
      await historyRepository.deleteAll([1, 1, 2, 3, 9]);
      expect(isar.historys.where().findAllSync().single.id, 4);
      final changes = isar.changedParts.where().findAllSync();
      expect(changes.map((row) => row.clientId), [201, 202]);
      expect(
        changes.every((row) => row.actionType == ActionType.removeHistory),
        isTrue,
      );
      isar.writeTxnSync(
        () => isar.syncPreferences.putSync(
          SyncPreference(syncId: 1, syncOn: false),
        ),
      );
      await historyRepository.delete(4);
      expect(isar.historys.countSync(), 0);
      expect(isar.changedParts.countSync(), 2);
    },
  );
}
