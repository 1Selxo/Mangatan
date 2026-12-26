import 'dart:io';

import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/models/proto/BackupChapter.pb.dart';
import 'package:mangayomi/models/proto/BackupMihon.pb.dart';
import 'package:mangayomi/models/proto/DriveSync.pb.dart';
import 'package:mangayomi/services/sync/chimahon_drive_packets.dart';

void main() {
  const now = 1765432155555;
  late DriveDeltaPacket original;
  late ChimahonDrivePackets log;
  late DriveDeltaPacket edit;
  setUp(() {
    original = ChimahonDrivePackets.decode(
      File('test/fixtures/chimahon_drive/snapshot.pb.gz').readAsBytesSync(),
    );
    log = ChimahonDrivePackets()..add(original);
    edit = DriveDeltaPacket(
      deviceId: 'other',
      seq: Int64.ONE,
      createdAt: Int64(now),
    );
  });
  DriveDeltaPacket? save(BackupMihon data, {bool create = false}) =>
      (create ? ChimahonDrivePackets() : log).changes(
        data,
        deviceId: 'desktop',
        seq: 2,
        createdAt: now,
        isSnapshot: create,
      );

  test('an older metadata edit can carry a newer explicit unfavorite', () {
    edit.mangas.add(
      original.mangas.single.deepCopy()
        ..title = 'stale'
        ..updatedAt = original.createdAt - 1
        ..clearFavorite()
        ..favoriteUpdatedAt = Int64(now),
    );
    log
      ..add(edit)
      ..add(original);
    final data = log.toBackup();
    final manga = data.backupManga.single;
    expect(manga.title, '月');
    expect(manga.hasFavorite(), isTrue);
    expect(manga.favorite, isFalse);
    expect(manga.favoriteModifiedAt, Int64(now ~/ 1000));
    expect(save(data), isNull);
    manga
      ..favorite = true
      ..favoriteModifiedAt = Int64(now ~/ 1000 + 1);
    final restored = save(data)!.mangas.single;
    expect(restored.favorite, isTrue);
    expect(restored.updatedAt, original.createdAt);
    expect(restored.favoriteUpdatedAt, greaterThan(Int64(now)));
  });

  test('clearing episode progress survives an out-of-order replay', () {
    final old = original.episodes.single;
    edit.episodes.add(
      DriveEpisodeOp(
        animeSource: old.animeSource,
        animeUrl: old.animeUrl,
        url: old.url,
        totalSeconds: old.totalSeconds,
        updatedAt: Int64(now),
      ),
    );
    log
      ..add(edit)
      ..add(original);
    final data = log.toBackup();
    final episode = data.backupAnime.single.episodes.single;
    expect(episode.name, old.name);
    expect(episode.totalSeconds, old.totalSeconds);
    expect(episode.lastSecondSeen, Int64.ZERO);
    expect(episode.fillermark, isFalse);
    expect(save(data), isNull);
    episode
      ..lastSecondSeen = Int64(312000)
      ..lastModifiedAt = Int64(now + 1);
    final result = save(data)!;
    expect(result.episodes.single.lastSecondSeen, Int64(312000));
    expect(result.episodes.single.updatedAt, Int64(now + 1));
    expect(result.animes, isEmpty);
    expect(result.mangas, isEmpty);
  });

  test('category UUIDs match Kotlin and a tombstone prevents recreation', () {
    final data = log.toBackup();
    final snap = save(data, create: true)!;
    expect(
      snap.mangaCategoryOrder.orderedSyncIds,
      original.mangaCategoryOrder.orderedSyncIds,
    );
    expect(
      snap.mangaCategoryLinks.single.categorySyncIds,
      original.mangaCategoryLinks.single.categorySyncIds,
    );
    final category = original.mangaCategories.singleWhere(
      (c) => c.name == 'Reading',
    );
    edit.mangaCategories.add(
      category.deepCopy()
        ..updatedAt = Int64(now)
        ..deletedAt = Int64(now),
    );
    log
      ..add(edit)
      ..add(original);
    expect(log.toBackup().backupManga.single.categories, isEmpty);
    expect(save(data), isNull);
  });

  test('an updated custom title preserves the rest of the override set', () {
    final manga = original.mangas.single;
    edit.customMangaInfos.add(
      DriveCustomMangaInfoOp(
        mangaSource: manga.source,
        mangaUrl: manga.url,
        title: 'Custom',
        artist: 'Artist',
        genre: ['History'],
        updatedAt: Int64(now),
      ),
    );
    log.add(edit);
    final data = log.toBackup();
    expect(data.backupManga.single.customTitle, 'Custom');
    expect(save(data), isNull);
    data.backupManga.single.customTitle = 'My title';
    final change = save(data)!;
    expect(change.customMangaInfos.single.artist, 'Artist');
    expect(change.customMangaInfos.single.genre, ['History']);
    expect(change.customMangaInfos.single.title, 'My title');
    expect(change.mangas, isEmpty);
    final removed = edit.deepCopy()..seq = Int64(2);
    removed.customMangaInfos.single
      ..deleted = true
      ..updatedAt = Int64(now + 1);
    log.add(removed);
    expect(log.toBackup().backupManga.single.hasCustomTitle(), isFalse);
    expect(save(data), isNull);
  });

  test('a history reset wins over an older read without losing duration', () {
    final old = original.mangaHistory.single;
    edit.mangaHistory.add(
      old.deepCopy()
        ..clearLastRead()
        ..clearTimeRead()
        ..updatedAt = Int64(now),
    );
    log
      ..add(edit)
      ..add(original);
    final data = log.toBackup();
    final history = data.backupManga.single.history.single;
    expect(history.lastRead, Int64.ZERO);
    expect(history.readDuration, old.timeRead);
    history.lastRead = old.lastRead;
    expect(save(data), isNull);
  });

  test(
    'unstarted local chapters and unresolved remote rows stay out of deltas',
    () {
      final data = log.toBackup();
      data.backupManga.single.chapters.add(
        BackupChapter(url: '/unread', name: 'Not started'),
      );
      edit.chapters.add(
        original.chapters.single.deepCopy()..mangaUrl = '/another',
      );
      log.add(edit);
      expect(save(data), isNull);
      expect(save(BackupMihon()), isNull);
      expect(log.toBackup().backupManga.single.chapters, hasLength(1));
    },
  );
}
