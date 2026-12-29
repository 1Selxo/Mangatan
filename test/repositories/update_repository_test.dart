import 'dart:async';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/models/changed.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/sync_preference.dart';
import 'package:mangayomi/models/update.dart';
import 'package:mangayomi/repositories/db.dart';
import 'package:mangayomi/repositories/db_write_queue.dart';
import 'package:mangayomi/repositories/update_repository.dart';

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
    dir = await Directory.systemTemp.createTemp('update_repository');
    isar = await Isar.open(
      [
        UpdateSchema,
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

  Update entry(int id, int parent) => Update(
    id: id,
    clientId: 100 + id,
    mangaId: parent,
    chapterName: 'Chapter $id',
    date: '10',
  );

  test(
    'Updates switches live watches as titles enter or leave the search',
    () async {
      isar.writeTxnSync(
        () => isar.updates.putAllSync([entry(1, 10), entry(2, 20)]),
      );
      final titles = StreamController<List<int>>();
      final iterator = StreamIterator(
        updateRepository.watchForTitles(titles.stream),
      );
      Future<List<int?>> next() async {
        expect(
          await iterator.moveNext().timeout(const Duration(seconds: 5)),
          isTrue,
        );
        return [for (final row in iterator.current) row.id];
      }

      try {
        titles.add([10]);
        expect(await next(), [1]);
        titles.add([20, 20]);
        expect(await next(), [2]);
        isar.writeTxnSync(() => isar.updates.putSync(entry(3, 20)));
        expect(await next(), [2, 3]);
        titles.add([]);
        expect(await next(), isEmpty);
        titles.add([10]);
        expect(await next(), [1]);
      } finally {
        await iterator.cancel();
        expect(titles.hasListener, isFalse);
        await titles.close();
      }
    },
  );

  test('bulk update removal records only persisted rows', () async {
    isar.writeTxnSync(() {
      isar.syncPreferences.putSync(SyncPreference(syncId: 1, syncOn: true));
      isar.updates.putAllSync([entry(1, 10), entry(2, 20)]);
    });
    await updateRepository.deleteAll([2, 2, 99]);
    expect(isar.updates.where().findAllSync().single.id, 1);
    final change = isar.changedParts.where().findAllSync().single;
    expect(change.actionType, ActionType.removeUpdate);
    expect(change.clientId, 102);
  });
}
