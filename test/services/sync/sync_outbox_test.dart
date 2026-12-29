import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/models/category.dart';
import 'package:mangayomi/models/changed.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/history.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/track.dart';
import 'package:mangayomi/models/update.dart';
import 'package:mangayomi/repositories/changed_part_repository.dart';
import 'package:mangayomi/repositories/db.dart';
import 'package:mangayomi/repositories/db_write_queue.dart';

import '../../test_utils/isar_library.dart';

void main() {
  late Directory directory;

  setUpAll(() async {
    await Isar.initializeIsarCore(
      libraries: {Abi.current(): await isarTestLibraryPath()},
    );
  });

  setUp(() async {
    dbWriteQueue.reset();
    directory = await Directory.systemTemp.createTemp('sync_outbox');
    isar = await Isar.open(
      [
        CategorySchema,
        MangaSchema,
        ChapterSchema,
        HistorySchema,
        TrackSchema,
        UpdateSchema,
        ChangedPartSchema,
      ],
      directory: directory.path,
      name: 'sync_outbox_${directory.path.hashCode}',
    );
  });

  tearDown(() async {
    await isar.close(deleteFromDisk: true);
    await directory.delete(recursive: true);
  });

  test(
    'queued backfill preserves edits and never resurrects deleted rows',
    () async {
      isar.writeTxnSync(() {
        isar.chapters.putAllSync([
          Chapter(id: 1, mangaId: 1, name: 'Removed'),
          Chapter(id: 2, mangaId: 1, name: 'Original'),
          Chapter(id: 3, mangaId: 1, name: 'Legacy', clientId: 0),
          Chapter(id: 4, mangaId: 1, name: 'Existing', clientId: 88),
        ]);
        isar.categorys.putSync(
          Category(name: 'C', forItemType: ItemType.manga),
        );
        isar.mangas.putSync(
          Manga(
            name: 'M',
            source: 'A',
            link: '/title',
            sourceId: null,
            author: '',
            artist: '',
            genre: [],
            imageUrl: '',
            lang: 'ja',
            description: '',
            status: Status.unknown,
          ),
        );
        isar.tracks.putSync(Track(status: TrackStatus.reading));
        isar.historys.putSync(
          History(
            itemType: ItemType.manga,
            chapterId: 2,
            mangaId: 1,
            date: '456',
          ),
        );
        isar.updates.putSync(
          Update(mangaId: 1, chapterName: 'New', date: '123'),
        );
      });
      var last = 100;
      final pending = dbWriteQueue.run(() {
        isar.writeTxnSync(() {
          isar.chapters.deleteSync(1);
          isar.chapters.putSync(isar.chapters.getSync(2)!..name = 'Edited');
        });
      });
      await changedPartRepository.backfillMissingClientIds(() => ++last);
      await pending;
      expect(isar.chapters.getSync(1), isNull);
      expect(isar.chapters.getSync(2)!.name, 'Edited');
      expect(isar.chapters.getSync(4)!.clientId, 88);
      final assigned = [
        isar.chapters.getSync(2)!.clientId,
        isar.chapters.getSync(3)!.clientId,
        isar.categorys.where().findFirstSync()!.clientId,
        isar.mangas.where().findFirstSync()!.clientId,
        isar.tracks.where().findFirstSync()!.clientId,
        isar.historys.where().findFirstSync()!.clientId,
        isar.updates.where().findFirstSync()!.clientId,
      ];
      expect(assigned.nonNulls.where((id) => id > 100).toSet().length, 7);
      await changedPartRepository.backfillMissingClientIds(
        () => throw StateError('already assigned'),
      );
    },
  );

  test(
    'queued deletions deduplicate by remote identity across local ID reuse',
    () async {
      for (final id in [101, 101, 102]) {
        changedPartRepository.add(
          ActionType.removeChapter,
          5,
          '{}',
          true,
          clientId: id,
        );
      }
      await dbWriteQueue.run(() {});
      await isar.writeTxn(
        () => changedPartRepository.addAsync(
          ActionType.removeChapter,
          5,
          'latest',
          false,
          clientId: 102,
        ),
      );
      final rows = changedPartRepository.getAll();
      expect(rows.map((row) => row.clientId), [101, 102]);
      expect(rows.last.data, '"latest"');
    },
  );

  test(
    'acknowledgement keeps deletions added or updated during upload',
    () async {
      void remove(int id, String data) => changedPartRepository.add(
        ActionType.removeItem,
        id,
        data,
        false,
        clientId: id + 10,
      );
      isar.writeTxnSync(() {
        remove(1, 'one');
        remove(2, 'two');
      });
      final snapshot = changedPartRepository.getAll();
      isar.writeTxnSync(() {
        remove(2, 'new');
        remove(3, 'three');
      });
      await changedPartRepository.acknowledge(snapshot);
      final pending = changedPartRepository.getAll();
      expect(pending.map((row) => row.clientId), [12, 13]);
      expect(pending.first.data, '"new"');
    },
  );
}
