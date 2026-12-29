import 'dart:async';

import 'package:isar_community/isar.dart';
import 'package:mangayomi/repositories/changed_part_repository.dart';
import 'package:mangayomi/repositories/db.dart';
import 'package:mangayomi/models/changed.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/update.dart';
import 'package:mangayomi/repositories/db_write_queue.dart';

class UpdateRepository {
  List<Update> getAll() => isar.updates.filter().idIsNotNull().findAllSync();

  List<Update> getChangedSince(int since) => isar.updates
      .filter()
      .updatedAtGreaterThan(since, include: true)
      .findAllSync();

  Update? getByClientId(int clientId) =>
      isar.updates.where().clientIdEqualTo(clientId).findFirstSync();

  Update? findByMangaIdAndChapterName(int? mangaId, String? chapterName) => isar
      .updates
      .where()
      .mangaIdEqualTo(mangaId)
      .filter()
      .chapterNameEqualTo(chapterName)
      .findFirstSync();

  // Async twin, for callers already inside an async writeTxn/writeTransactionAsync
  // — Isar rejects a sync findAllSync() call from inside an async transaction.
  Future<List<Update>> getAllAsync() =>
      isar.updates.filter().idIsNotNull().findAll();

  List<Update> getAllByMangaId(int? mangaId) => mangaId == null
      ? const []
      : isar.updates.where().mangaIdEqualTo(mangaId).findAllSync();

  /// The updates of [itemType] whose chapter is still unread: what the tab's
  /// count shows, as the navigation badge counts across every type.
  Stream<List<Update>> watchUnreadByItemType(ItemType itemType) => isar.updates
      .filter()
      .chapter((q) => q.manga((q) => q.itemTypeEqualTo(itemType)))
      .chapter((c) => c.not().isReadEqualTo(true))
      .watch(fireImmediately: true);

  Future<List<Id>> getIdsByItemType(ItemType itemType) => isar.updates
      .filter()
      .idIsNotNull()
      .chapter((q) => q.manga((q) => q.itemTypeEqualTo(itemType)))
      .idProperty()
      .findAll();

  // Filter unread in the query itself — loading every linked chapter with
  // loadSync() in the builder ran N+1 sync DB reads on the always-mounted nav
  // bar for every update write.
  Stream<List<Update>> watchUnreadExcludingHiddenItemTypes({
    required bool hideManga,
    required bool hideAnime,
    required bool hideNovel,
  }) => isar.updates
      .filter()
      .optional(
        hideManga,
        (q) => q.chapter(
          (c) => c.manga((m) => m.not().itemTypeEqualTo(ItemType.manga)),
        ),
      )
      .optional(
        hideAnime,
        (q) => q.chapter(
          (c) => c.manga((m) => m.not().itemTypeEqualTo(ItemType.anime)),
        ),
      )
      .optional(
        hideNovel,
        (q) => q.chapter(
          (c) => c.manga((m) => m.not().itemTypeEqualTo(ItemType.novel)),
        ),
      )
      .chapter((c) => c.not().isReadEqualTo(true))
      .watch(fireImmediately: true);

  Stream<List<Update>> watchByMangaIds(List<int> mangaIds) => mangaIds.isEmpty
      ? Stream.value(const [])
      : isar.updates
            .where()
            .anyOf(mangaIds.toSet(), (q, int id) => q.mangaIdEqualTo(id))
            .watch(fireImmediately: true);

  /// Each Isar watch stays open indefinitely. Switch watches when a title
  /// joins or leaves the selection, including while the tab stays mounted.
  Stream<List<Update>> watchForTitles(Stream<List<int>> titles) =>
      Stream.multi((events) {
        StreamSubscription<List<Update>>? current;
        final selection = titles.listen(
          (ids) {
            unawaited(current?.cancel());
            current = watchByMangaIds(ids)
                .listen(events.add, onError: events.addError);
          },
          onError: events.addError,
          onDone: events.close,
        );
        events.onCancel = () async {
          await selection.cancel();
          await current?.cancel();
        };
      });

  int countByMangaIds(List<int> mangaIds) => isar.updates
      .filter()
      .anyOf(mangaIds, (q, id) => q.mangaIdEqualTo(id))
      .countSync();

  Future<void> deleteAll(List<int> ids) => dbWriteQueue.run(() {
    if (ids.isEmpty) return;
    isar.writeTxnSync(() {
      final unique = ids.toSet().toList();
      final rows = isar.updates.getAllSync(unique).nonNulls;
      changedPartRepository.recordRemovals(
        ActionType.removeUpdate,
        rows.map((row) => (id: row.id, clientId: row.clientId)),
      );
      isar.updates.deleteAllSync(unique);
    });
  });

  // Sync primitive below is for callers already inside a write transaction
  // opened by transaction()/writeTransaction() — it doesn't queue on its own.
  void deleteAllByMangaIdSync(int? mangaId) =>
      isar.updates.where().mangaIdEqualTo(mangaId).deleteAllSync();

  void putSync(Update update) => isar.updates.putSync(update);

  void deleteSync(int id) => isar.updates.deleteSync(id);

  void putAllSync(List<Update> updates) => isar.updates.putAllSync(updates);

  void clearSync() => isar.updates.clearSync();

  Future<void> putAllAsync(List<Update> updates) =>
      isar.updates.putAll(updates);

  Future<int> putAsync(Update update) => isar.updates.put(update);

  Future<bool> deleteAsync(int id) => isar.updates.delete(id);

  // Escape hatch for update-rooted transactions too specific to name.
  Future<T> transaction<T>(FutureOr<T> Function() body) =>
      dbWriteQueue.run(body);

  // Same, but opens the write transaction too, so callers never touch isar.
  Future<T> writeTransaction<T>(T Function() body) =>
      dbWriteQueue.run(() => isar.writeTxnSync(body));

  Future<T> writeTransactionAsync<T>(Future<T> Function() body) =>
      dbWriteQueue.run(() => isar.writeTxn(body));
}

final updateRepository = UpdateRepository();
