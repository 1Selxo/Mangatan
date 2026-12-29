import 'dart:async';

import 'package:isar_community/isar.dart';
import 'package:mangayomi/repositories/changed_part_repository.dart';
import 'package:mangayomi/repositories/db.dart';
import 'package:mangayomi/models/changed.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/history.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/repositories/db_write_queue.dart';
import 'package:mangayomi/utils/activity_timestamp.dart';

class HistoryRepository {
  Stream<List<Chapter?>> watchRecentChapters({required int limit}) => isar
      .historys
      .filter()
      .chapterIdIsNotNull()
      .sortByDateDesc()
      .limit(limit)
      .watch(fireImmediately: true)
      .asyncMap((rows) async {
        final chapters = await isar.chapters.getAll(
          rows.map((row) => row.chapterId!).toList(),
        );
        return [
          for (var i = 0; i < rows.length; i++)
            chapters[i]?.mangaId == rows[i].mangaId ? chapters[i] : null,
        ];
      });

  /// Restores and sync can insert chapters out of reading order. Ignore
  /// orphaned records and never resume another title through a reused ID.
  Chapter? mostRecentChapter(int mangaId, {List<History>? entries}) {
    final rows = (entries?.toList() ?? getAllByMangaId(mangaId))
      ..sort(
        (a, b) => activityTimestamp(
          b.date,
          b.updatedAt,
        ).compareTo(activityTimestamp(a.date, a.updatedAt)),
      );
    for (final row in rows) {
      final id = row.chapterId;
      if (id == null) continue;
      final chapter = isar.chapters.getSync(id);
      if (chapter?.mangaId == mangaId) return chapter;
    }
    return null;
  }

  bool isEmptyForManga(int? mangaId) => mangaId == null
      ? true
      : isar.historys.where().mangaIdEqualTo(mangaId).isEmptySync();

  History? findFirstByMangaId(int? mangaId) => mangaId == null
      ? null
      : isar.historys.where().mangaIdEqualTo(mangaId).findFirstSync();

  History? findByChapterId(int? chapterId) => chapterId == null
      ? null
      : isar.historys.where().chapterIdEqualTo(chapterId).findFirstSync();

  // History and chapter rows may have been imported independently. Skip
  // deleted chapters and reused IDs, then resume the next valid entry.
  Chapter? getLatestChapter([ItemType? itemType]) {
    var filter = isar.historys.filter().chapterIdIsNotNull();
    if (itemType != null) {
      filter = filter.and().group(
        (q) => q
            .itemTypeEqualTo(itemType)
            .or()
            .chapter((q) => q.manga((q) => q.itemTypeEqualTo(itemType))),
      );
    }
    final query = filter.sortByDateDesc();
    const batchSize = 32;
    for (var offset = 0; ; offset += batchSize) {
      final rows = query.offset(offset).limit(batchSize).findAllSync();
      for (final row in rows) {
        final chapter = isar.chapters.getSync(row.chapterId!);
        if (chapter == null || chapter.mangaId != row.mangaId) continue;
        final parent = chapter.manga.value;
        if (parent != null &&
            parent.id == row.mangaId &&
            (itemType == null || itemType == parent.itemType)) {
          return chapter;
        }
      }
      if (rows.length < batchSize) return null;
    }
  }

  List<History> getAll() => isar.historys.filter().idIsNotNull().findAllSync();

  List<History> getChangedSince(int since) => isar.historys
      .filter()
      .updatedAtGreaterThan(since, include: true)
      .findAllSync();

  History? getByClientId(int clientId) =>
      isar.historys.where().clientIdEqualTo(clientId).findFirstSync();

  // Async twin, for callers already inside an async writeTxn/writeTransactionAsync
  // — Isar rejects a sync findAllSync() call from inside an async transaction.
  Future<List<History>> getAllAsync() =>
      isar.historys.filter().idIsNotNull().findAll();

  Stream<List<History>> watchByItemType(ItemType itemType) => isar.historys
      .filter()
      .idIsNotNull()
      .and()
      .chapter((q) => q.manga((q) => q.itemTypeEqualTo(itemType)))
      .watch(fireImmediately: true);

  Stream<List<History>> watchByMangaId(int mangaId) => isar.historys
      .where()
      .mangaIdEqualTo(mangaId)
      .watch(fireImmediately: true);

  // idIsNotNull() removed — every Isar document has a non-null id.
  // The itemType hash-index on History + the link traversal does the filtering.
  Stream<List<History>> watchByItemTypeAndSearch(
    ItemType itemType,
    String search,
  ) => isar.historys
      .filter()
      .chapter(
        (q) => q.manga(
          (q) => q
              .itemTypeEqualTo(itemType)
              .and()
              .nameContains(search, caseSensitive: false),
        ),
      )
      .watch(fireImmediately: true);

  Future<List<Id>> getIdsByItemType(ItemType itemType) => isar.historys
      .filter()
      .chapter((q) => q.manga((q) => q.itemTypeEqualTo(itemType)))
      .idProperty()
      .findAll();

  Future<List<int?>> getReadingTimesByItemType(ItemType itemType) => isar
      .historys
      .filter()
      .itemTypeEqualTo(itemType)
      .readingTimeSecondsProperty()
      .findAll();

  List<History> getAllByMangaId(int? mangaId) => mangaId == null
      ? const []
      : isar.historys.where().mangaIdEqualTo(mangaId).findAllSync();

  int countByMangaIds(List<int> mangaIds) => isar.historys
      .filter()
      .anyOf(mangaIds, (q, id) => q.mangaIdEqualTo(id))
      .countSync();

  List<History> getAllByMangaIdSortedByDate(int? mangaId) =>
      isar.historys.filter().mangaIdEqualTo(mangaId).sortByDate().findAllSync();

  // Stamps updatedAt for callers that just want to persist a mutated History
  // they already hold, without setting the timestamp themselves. Also saves
  // its chapter link, since every current caller needs that too.
  Future<void> save(History history) => dbWriteQueue.run(() {
    isar.writeTxnSync(() {
      history.updatedAt = DateTime.now().millisecondsSinceEpoch;
      isar.historys.putSync(history);
      history.chapter.saveSync();
    });
  });

  Future<void> deleteAll(List<int> ids) => dbWriteQueue.run(() {
    if (ids.isEmpty) return;
    isar.writeTxnSync(() {
      final unique = ids.toSet().toList();
      final rows = isar.historys.getAllSync(unique).nonNulls;
      changedPartRepository.recordRemovals(
        ActionType.removeHistory,
        rows.map((row) => (id: row.id, clientId: row.clientId)),
      );
      isar.historys.deleteAllSync(unique);
    });
  });

  Future<void> delete(int id) => deleteAll([id]);

  // Sync primitives below are for callers already inside a write transaction
  // opened by transaction()/writeTransaction() — they don't queue on their own.

  void deleteSync(int id) => isar.historys.deleteSync(id);

  void putSync(History history) => isar.historys.putSync(history);

  void putAllSync(List<History> histories) =>
      isar.historys.putAllSync(histories);

  void clearSync() => isar.historys.clearSync();

  Future<int> putAsync(History history) => isar.historys.put(history);

  Future<bool> deleteAsync(int id) => isar.historys.delete(id);

  // Escape hatch for history-rooted transactions too specific to name.
  Future<T> transaction<T>(FutureOr<T> Function() body) =>
      dbWriteQueue.run(body);

  // Same, but opens the write transaction too, so callers never touch isar.
  Future<T> writeTransaction<T>(T Function() body) =>
      dbWriteQueue.run(() => isar.writeTxnSync(body));

  Future<T> writeTransactionAsync<T>(Future<T> Function() body) =>
      dbWriteQueue.run(() => isar.writeTxn(body));
}

final historyRepository = HistoryRepository();
