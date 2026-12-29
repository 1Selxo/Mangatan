import 'dart:convert';

import 'package:isar_community/isar.dart';
import 'package:mangayomi/models/category.dart';
import 'package:mangayomi/models/changed.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/history.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/track.dart';
import 'package:mangayomi/models/update.dart';
import 'package:mangayomi/repositories/db.dart';
import 'package:mangayomi/repositories/db_write_queue.dart';
import 'package:mangayomi/repositories/sync_preference_repository.dart';

// The sync engine's local outbox: one row per pending change to push on the
// next sync. [writeTxn] on the write methods below mirrors the original
// call sites - false means the caller already has a write transaction open
// (e.g. inside another repository's queued transaction) and this must NOT
// open or queue one of its own, since Isar only allows one at a time.
class ChangedPartRepository {
  List<ChangedPart> getAll() =>
      isar.changedParts.filter().idIsNotNull().findAllSync();

  List<ChangedPart> getByActions(List<ActionType> actionTypes) {
    var query = isar.changedParts
        .filter()
        .idIsNotNull()
        .and()
        .actionTypeEqualTo(actionTypes.first);
    for (final at in actionTypes.skip(1)) {
      query = query.or().actionTypeEqualTo(at);
    }
    return query.findAllSync();
  }

  void recordIfSyncOn(
    ActionType action,
    int? isarId,
    Object data,
    bool writeTxn, {
    int? clientId,
    int syncId = 1,
  }) {
    if (!(syncPreferenceRepository.getById(syncId)?.syncOn ?? false)) return;
    add(action, isarId, data, writeTxn, clientId: clientId);
  }

  /// Called from the same transaction as a bulk history or updates removal.
  /// Only rows that already had a sync identity can exist on another device.
  /// Read the outbox once, even when clearing thousands of entries.
  void recordRemovals(
    ActionType action,
    Iterable<({int? id, int? clientId})> rows,
  ) {
    final sent = {
      for (final row in rows)
        if (row.clientId != null && row.clientId! > 0) row.clientId!: row.id,
    };
    if (sent.isEmpty || syncPreferenceRepository.getById(1)?.syncOn != true) {
      return;
    }
    final existing = getByActions([action])
        .map((part) => part.clientId)
        .toSet();
    sent.removeWhere((id, _) => existing.contains(id));
    if (sent.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    isar.changedParts.putAllSync([
      for (final entry in sent.entries)
        ChangedPart(
          actionType: action,
          isarId: entry.value,
          clientId: entry.key,
          data: '{}',
          clientDate: now,
        ),
    ]);
  }

  // A restore may reuse the local ID of a deleted row. Distinguish
  // remote identities and perform the lookup in the same transaction as
  // the write, including for callers queued behind another deletion.
  QueryBuilder<ChangedPart, ChangedPart, QAfterFilterCondition> _pending(
    ActionType action,
    int? isarId,
    int? clientId,
  ) {
    final query = isar.changedParts.filter().actionTypeEqualTo(action);
    return clientId == null
        ? query.isarIdEqualTo(isarId).clientIdIsNull()
        : query.clientIdEqualTo(clientId);
  }

  void add(
    ActionType action,
    int? isarId,
    Object data,
    bool writeTxn, {
    int? clientId,
  }) {
    final part = ChangedPart(
      actionType: action,
      isarId: isarId,
      clientId: clientId,
      data: jsonEncode(data),
      clientDate: DateTime.now().millisecondsSinceEpoch,
    );
    void putChangedPart() {
      final previous = _pending(action, isarId, clientId).findFirstSync();
      if (previous != null) part.id = previous.id;
      isar.changedParts.putSync(part);
    }

    if (writeTxn) {
      dbWriteQueue.run(() => isar.writeTxnSync(putChangedPart));
    } else {
      putChangedPart();
    }
  }

  Future<void> addAsync(
    ActionType action,
    int? isarId,
    Object data,
    bool writeTxn, {
    int? clientId,
  }) async {
    final part = ChangedPart(
      actionType: action,
      isarId: isarId,
      clientId: clientId,
      data: jsonEncode(data),
      clientDate: DateTime.now().millisecondsSinceEpoch,
    );
    Future<void> putChangedPart() async {
      final previous = await _pending(action, isarId, clientId).findFirst();
      if (previous != null) part.id = previous.id;
      await isar.changedParts.put(part);
    }

    if (writeTxn) {
      await dbWriteQueue.run(() => isar.writeTxn(putChangedPart));
    } else {
      await putChangedPart();
    }
  }

  /// Only acknowledge the snapshot sent to the host. Clearing by action
  /// type would also discard deletions made while the request was in flight.
  Future<void> acknowledge(List<ChangedPart> sent) async {
    if (sent.isEmpty) return;
    await dbWriteQueue.run(() {
      isar.writeTxnSync(() {
        final ids = <int>[];
        for (final part in sent) {
          final id = part.id;
          if (id == null) continue;
          final current = isar.changedParts.getSync(id);
          if (current != null &&
              current.actionType == part.actionType &&
              current.clientId == part.clientId &&
              current.isarId == part.isarId &&
              current.clientDate == part.clientDate &&
              current.data == part.data) {
            ids.add(id);
          }
        }
        if (ids.isNotEmpty) isar.changedParts.deleteAllSync(ids);
      });
    });
  }

  Future<void> clear(List<ActionType> actions, bool txn) async {
    var temp = isar.changedParts.filter().actionTypeEqualTo(actions.first);
    for (ActionType action in actions.skip(1)) {
      temp = temp.or().actionTypeEqualTo(action);
    }
    final ids = await temp.idProperty().findAll();
    if (txn) {
      await dbWriteQueue.run(
        () => isar.writeTxn(() => isar.changedParts.deleteAll(ids)),
      );
    } else {
      await isar.changedParts.deleteAll(ids);
    }
  }

  void clearAll(bool txn) {
    if (txn) {
      dbWriteQueue.run(
        () => isar.writeTxnSync(() => isar.changedParts.clearSync()),
      );
    } else {
      isar.changedParts.clearSync();
    }
  }

  /// The clientId index stores null before positive IDs. Use it to avoid
  /// scanning six collections every startup. Read inside the queued write
  /// to avoid restoring a deleted row or overwriting a newer edit.
  Future<void> backfillMissingClientIds(
    int Function() generateId,
  ) => dbWriteQueue.run(() {
    isar.writeTxnSync(() {
      for (final row
          in isar.categorys.where().clientIdLessThan(1).findAllSync()) {
        isar.categorys.putSync(row..clientId = generateId());
      }
      for (final row in isar.mangas.where().clientIdLessThan(1).findAllSync()) {
        isar.mangas.putSync(row..clientId = generateId());
      }
      for (final row
          in isar.chapters.where().clientIdLessThan(1).findAllSync()) {
        isar.chapters.putSync(row..clientId = generateId());
      }
      for (final row in isar.tracks.where().clientIdLessThan(1).findAllSync()) {
        isar.tracks.putSync(row..clientId = generateId());
      }
      for (final row
          in isar.historys.where().clientIdLessThan(1).findAllSync()) {
        isar.historys.putSync(row..clientId = generateId());
      }
      for (final row
          in isar.updates.where().clientIdLessThan(1).findAllSync()) {
        isar.updates.putSync(row..clientId = generateId());
      }
    });
  });
}

final changedPartRepository = ChangedPartRepository();
