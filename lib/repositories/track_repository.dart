import 'dart:async';

import 'package:collection/collection.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/repositories/changed_part_repository.dart';
import 'package:mangayomi/repositories/db.dart';
import 'package:mangayomi/models/changed.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/track.dart';
import 'package:mangayomi/models/track_preference.dart';
import 'package:mangayomi/repositories/db_write_queue.dart';

class TrackRepository {
  TrackPreference? getPreferenceById(int id) =>
      isar.trackPreferences.getSync(id);

  List<Track> getBySyncIdAndMangaId(int? syncId, int? mangaId) => isar.tracks
      .where()
      .mangaIdEqualToAnyItemType(mangaId)
      .filter()
      .syncIdEqualTo(syncId)
      .findAllSync();

  Stream<List<TrackPreference>> watchAllNotRefreshing() => isar.trackPreferences
      .filter()
      .syncIdIsNotNull()
      .anyOf([false, null], (q, e) => q.refreshingEqualTo(e))
      .watch(fireImmediately: true);

  Stream<List<TrackPreference>> watchAllWithSyncId() => isar.trackPreferences
      .filter()
      .syncIdIsNotNull()
      .watch(fireImmediately: true);

  Stream<List<Track>> watchByItemTypeWithMangaId(ItemType itemType) => isar
      .tracks
      .filter()
      .itemTypeEqualTo(itemType)
      .mangaIdIsNotNull()
      .watch(fireImmediately: true);

  Stream<List<Track>> watchByItemTypeAndSyncId(ItemType itemType, int syncId) =>
      isar.tracks
          .filter()
          .idIsNotNull()
          .itemTypeEqualTo(itemType)
          .syncIdEqualTo(syncId)
          .watch(fireImmediately: true);

  Stream<List<Track>> watchByMediaIdAndItemType(
    int mediaId,
    ItemType itemType,
  ) => isar.tracks
      .filter()
      .idIsNotNull()
      .mediaIdEqualTo(mediaId)
      .itemTypeEqualTo(itemType)
      .watch(fireImmediately: true);

  Stream<List<Track>> watchBySyncIdAndMangaId(int? syncId, int mangaId) => isar
      .tracks
      .filter()
      .idIsNotNull()
      .syncIdEqualTo(syncId)
      .mangaIdEqualTo(mangaId)
      .watch(fireImmediately: true);

  Stream<List<Track>> watchByMangaId(int mangaId) => isar.tracks
      .filter()
      .idIsNotNull()
      .mangaIdEqualTo(mangaId)
      .watch(fireImmediately: true);

  List<Track> getAllByMangaIdItemType(int mangaId, ItemType itemType) => isar
      .tracks
      .where()
      .mangaIdItemTypeEqualTo(mangaId, itemType)
      .findAllSync();

  Future<TrackPreference?> findPreferenceBySyncIdAsync(int? syncId) =>
      isar.trackPreferences.filter().syncIdEqualTo(syncId).findFirst();

  Stream<List<Track>> watchByEitherMediaId(int? mediaId, int? altMediaId) =>
      isar.tracks
          .filter()
          .idIsNotNull()
          .mediaIdEqualTo(mediaId)
          .or()
          .mediaIdEqualTo(altMediaId)
          .watch(fireImmediately: true);

  TrackPreference? findPreferenceBySyncId(int? syncId) => isar.trackPreferences
      .filter()
      .syncIdIsNotNull()
      .syncIdEqualTo(syncId)
      .findFirstSync();

  List<Track> getAllByMangaId(int? mangaId) => mangaId == null
      ? const []
      : isar.tracks.where().mangaIdEqualToAnyItemType(mangaId).findAllSync();

  /// What the tracker [syncId] holds for [itemType].
  List<Track> getBySyncIdAndItemType(int syncId, ItemType itemType) => isar
      .tracks
      .filter()
      .syncIdEqualTo(syncId)
      .itemTypeEqualTo(itemType)
      .findAllSync();

  /// The series the tracker [syncId] holds an entry for.
  Set<int> mangaIdsBySyncId(int syncId) => {
    for (final track in isar.tracks.where().syncIdEqualTo(syncId).findAllSync())
      ?track.mangaId,
  };

  List<Track> getAll() => isar.tracks.filter().idIsNotNull().findAllSync();

  /// How many entries are tracked on the tracker [syncId].
  int countBySyncId(int syncId) =>
      isar.tracks.where().syncIdEqualTo(syncId).countSync();

  List<Track> getChangedSince(int since) => isar.tracks
      .filter()
      .updatedAtGreaterThan(since, include: true)
      .findAllSync();

  Track? getByClientId(int clientId) =>
      isar.tracks.where().clientIdEqualTo(clientId).findFirstSync();

  Track? findBySyncIdAndMangaId(int? syncId, int? mangaId) => isar.tracks
      .where()
      .mangaIdEqualToAnyItemType(mangaId)
      .filter()
      .syncIdEqualTo(syncId)
      .findFirstSync();

  // Async twin, for callers already inside an async writeTxn/writeTransactionAsync
  // — Isar rejects a sync findAllSync() call from inside an async transaction.
  Future<List<Track>> getAllAsync() =>
      isar.tracks.filter().idIsNotNull().findAll();

  Stream<List<Track>> watchAll() =>
      isar.tracks.where().watch(fireImmediately: true);

  List<TrackPreference> getAllPreferences() =>
      isar.trackPreferences.filter().syncIdIsNotNull().findAllSync();

  Future<List<TrackPreference>> getAllPreferencesWithSyncId() =>
      isar.trackPreferences.filter().syncIdIsNotNull().findAll();

  int? getMediaIdBySyncAndManga(int syncId, int mangaId) => isar.tracks
      .filter()
      .syncIdEqualTo(syncId)
      .mangaIdEqualTo(mangaId)
      .findFirstSync()
      ?.mediaId;

  Future<void> savePreference(TrackPreference preference) => dbWriteQueue.run(
    () => isar.writeTxnSync(() => isar.trackPreferences.putSync(preference)),
  );

  // A refresh flag is a field edit. Writing a stale preference here can
  // roll back a token renewal or bring back an account after logout.
  Future<void> setRefreshing(int syncId, bool refreshing) =>
      dbWriteQueue.run(() {
        isar.writeTxnSync(() {
          final current = isar.trackPreferences.getSync(syncId);
          if (current == null || current.refreshing == refreshing) return;
          isar.trackPreferences.putSync(current..refreshing = refreshing);
        });
      });

  Future<void> putAllPreferences(List<TrackPreference> preferences) =>
      dbWriteQueue.run(
        () => isar.writeTxn(() => isar.trackPreferences.putAll(preferences)),
      );

  Future<void> deletePreference(int syncId) => dbWriteQueue.run(
    () => isar.writeTxnSync(() => isar.trackPreferences.deleteSync(syncId)),
  );

  /// A tracker holds one entry per title. A new match can replace the
  /// remote media ID, but keeps this entry's local and sync identities.
  /// Resolve the current row inside the write to serialize rapid matches.
  Future<void> save(Track track, {bool refreshOnly = false}) =>
      dbWriteQueue.run(() {
        isar.writeTxnSync(() {
          final parent = track.mangaId;
          final tracker = track.syncId;
          if (parent == null ||
              tracker == null ||
              isar.mangas.getSync(parent)?.itemType != track.itemType) {
            return;
          }
          final id = track.id;
          final bound = id != null && id != Isar.autoIncrement;
          final existing = bound
              ? isar.tracks.getSync(id)
              : findBySyncIdAndMangaId(tracker, parent);
          // A delayed answer for an edited or removed match must not restore it
          // or overwrite a different match made while the request was running.
          if (bound && (existing == null || !_sameMatch(existing, track))) {
            return;
          }
          if (refreshOnly &&
              (existing == null ||
                  existing.updatedAt != track.updatedAt ||
                  const MapEquality<String, dynamic>().equals(
                    existing.toJson(),
                    track.toJson(),
                  ))) {
            return;
          }
          if (existing != null) {
            track
              ..id = existing.id
              ..clientId = existing.clientId ?? track.clientId;
          }
          track.updatedAt = DateTime.now().millisecondsSinceEpoch;
          isar.tracks.putSync(track);
        });
      });

  bool _sameMatch(Track current, Track expected) =>
      current.mangaId == expected.mangaId &&
      current.syncId == expected.syncId &&
      current.mediaId == expected.mediaId &&
      (expected.clientId == null || current.clientId == expected.clientId);

  Future<void> delete(Track track, {Object deletionData = '{}'}) =>
      dbWriteQueue.run(() {
        isar.writeTxnSync(() {
          final id = track.id;
          if (id == null) return;
          final current = isar.tracks.getSync(id);
          if (current == null || !_sameMatch(current, track)) return;
          isar.tracks.deleteSync(id);
          changedPartRepository.recordIfSyncOn(
            ActionType.removeTrack,
            id,
            deletionData,
            false,
            clientId: current.clientId,
          );
        });
      });

  // Async primitives below are for callers already inside a write
  // transaction opened by transaction()/writeTransaction() — they don't
  // queue on their own.
  Future<int> putAsync(Track track) => isar.tracks.put(track);

  Future<bool> deleteAsync(int id) => isar.tracks.delete(id);

  int putSync(Track track) => isar.tracks.putSync(track);

  void deleteSync(int id) => isar.tracks.deleteSync(id);

  void putAllSync(List<Track> tracks) => isar.tracks.putAllSync(tracks);

  void clearSync() => isar.tracks.clearSync();

  void putAllPreferencesSync(List<TrackPreference> preferences) =>
      isar.trackPreferences.putAllSync(preferences);

  void clearPreferencesSync() => isar.trackPreferences.clearSync();

  // Escape hatch for track-rooted transactions too specific to name.
  Future<T> transaction<T>(FutureOr<T> Function() body) =>
      dbWriteQueue.run(body);

  Future<T> writeTransaction<T>(T Function() body) =>
      dbWriteQueue.run(() => isar.writeTxnSync(body));

  Future<T> writeTransactionAsync<T>(Future<T> Function() body) =>
      dbWriteQueue.run(() => isar.writeTxn(body));
}

final trackRepository = TrackRepository();
