import 'dart:io';

import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/models/proto/BackupMihon.pb.dart';
import 'package:mangayomi/models/proto/BackupNovel.pb.dart';
import 'package:mangayomi/models/proto/DriveSync.pb.dart';
import 'package:mangayomi/services/sync/chimahon_drive_packets.dart';

// Produced by Chimahon's own DriveSyncCodec. See Fixtures.kt beside the files.
DriveDeltaPacket _packet(String name) => ChimahonDrivePackets.decode(
  File('test/fixtures/chimahon_drive/$name.pb.gz').readAsBytesSync(),
);

void main() {
  const timestamp = 1765432100123;
  final source = Int64(9007199254740993);

  DriveDeltaPacket? changes(ChimahonDrivePackets packets, BackupMihon backup) =>
      packets.changes(
        backup,
        deviceId: 'dart',
        seq: 1,
        createdAt: timestamp + 2000,
        isSnapshot: false,
      );

  test('decodes Kotlin defaults and projects a Drive snapshot', () {
    final snapshot = _packet('snapshot');
    expect(snapshot.hasSchemaVersion(), isFalse);
    expect(snapshot.schemaVersion, 2);
    expect(snapshot.isSnapshot, isTrue);
    expect(snapshot.deviceId, 'kotlin');
    expect(snapshot.seq, Int64.ONE);
    expect(snapshot.createdAt, Int64(timestamp));
    expect(snapshot.episodes.single.episodeNumber, -1);
    expect(snapshot.novels.single.source, Int64(-1501));

    final backup = (ChimahonDrivePackets()..add(snapshot)).toBackup();
    final manga = backup.backupManga.single;
    expect(manga.source, source);
    expect(manga.title, '月');
    expect(manga.genre, ['Mystery', 'Fantasy']);
    expect(manga.chapters.single.chapterNumber, 2.5);
    expect(manga.chapters.single.lastPageRead, Int64(7));
    expect(manga.chapters.single.bookmark, isTrue);
    expect(manga.history.single.url, '/moon/2.5');
    expect(manga.history.single.lastRead, Int64(timestamp));

    final categories = {for (final c in backup.backupCategories) c.name: c};
    final reading = categories['Reading']!;
    final later = categories['Later']!;
    expect(reading.order, lessThan(later.order));
    expect(reading.flags, Int64(17));
    expect(later.hidden, isTrue);
    expect(manga.categories, [reading.order]);

    final episode = backup.backupAnime.single.episodes.single;
    expect(episode.name, '星の海 ✨');
    expect(episode.fillermark, isTrue);
    expect(episode.lastSecondSeen, Int64(653210));
    expect(episode.totalSeconds, Int64(1440000));
    expect(episode.dateFetch, Int64(timestamp));

    final novel = backup.backupNovels.single;
    expect(novel.title, '風の道');
    expect(novel.chapterIndex, 3);
    expect(novel.progress, 0.625);
    expect(novel.characterCount, 1234);
  });

  test('a Kotlin delta clears omitted defaults and retains other entries', () {
    final delta = _packet('delta');
    expect(delta.isSnapshot, isFalse);
    expect(delta.mangas, isEmpty);
    expect(delta.chapters.single.hasBookmark(), isFalse);
    expect(delta.chapters.single.hasLastPageRead(), isFalse);
    final packets = ChimahonDrivePackets()
      ..add(_packet('snapshot'))
      ..add(delta);
    final backup = packets.toBackup();
    final manga = backup.backupManga.single;
    final chapter = manga.chapters.single;
    expect(chapter.read, isTrue);
    expect(chapter.bookmark, isFalse);
    expect(chapter.lastPageRead, Int64.ZERO);
    expect(manga.history.single.lastRead, Int64(timestamp + 1000));
    expect(manga.history.single.readDuration, Int64(10000));
    expect(backup.backupAnime.single.episodes.single.name, '星の海 ✨');
    expect(backup.backupNovels.single.progress, 0.625);
  });

  test('editing one chapter emits only that operation in a gzip delta', () {
    final packets = ChimahonDrivePackets()
      ..add(_packet('snapshot'))
      ..add(_packet('delta'));
    final backup = packets.toBackup();
    const now = timestamp + 2000;
    expect(changes(packets, backup), isNull);
    backup.backupManga.single.chapters.single
      ..read = false
      ..bookmark = true
      ..lastPageRead = Int64(11)
      ..lastModifiedAt = Int64(now);
    final encoded = ChimahonDrivePackets.encode(changes(packets, backup)!);
    final packet = DriveDeltaPacket.fromBuffer(gzip.decode(encoded));
    expect(packet.schemaVersion, 2);
    expect(packet.deviceId, 'dart');
    expect(packet.seq, Int64.ONE);
    expect(packet.createdAt, Int64(now));
    expect(packet.isSnapshot, isFalse);
    expect(packet.mangas, isEmpty);
    expect(packet.mangaCategoryLinks, isEmpty);
    expect(packet.mangaHistory, isEmpty);
    expect(packet.episodes, isEmpty);
    expect(packet.novelChapters, isEmpty);
    final chapter = packet.chapters.single;
    expect(chapter.mangaSource, source);
    expect(chapter.mangaUrl, '/moon');
    expect(chapter.url, '/moon/2.5');
    expect(chapter.name, '月明かり');
    expect(chapter.chapterNumber, 2.5);
    expect(chapter.read, isFalse);
    expect(chapter.bookmark, isTrue);
    expect(chapter.lastPageRead, Int64(11));
    expect(chapter.updatedAt, Int64(now));
  });

  test('EPUB progress updates keep the original folder and volume URL', () {
    final snapshot = _packet('snapshot');
    final book = snapshot.novels.single
      ..url = 'local://shelf'
      ..localFolder = 'shelf';
    final volume = snapshot.novelChapters.single
      ..novelUrl = book.url
      ..url = '${book.url}/風の道.epub'
      ..bookmark = true;
    final packets = ChimahonDrivePackets()..add(snapshot);
    final backup = packets.toBackup();
    final novel = backup.backupNovels.single;
    expect(novel.id, '77be54616ce899fcaf6a97ef26e09400');
    novel
      ..chapterIndex = 4
      ..characterCount = 1650
      ..progress = 0.25;
    expect(changes(packets, backup), isNull, reason: 'The timestamp is stale');
    novel.lastModified = Int64(timestamp + 1234);
    final update = changes(packets, backup)!;
    expect(update.novels, isEmpty);
    final changed = update.novelChapters.single;
    expect(changed.novelSource, Int64(-1501));
    expect(changed.novelUrl, book.url);
    expect(changed.url, volume.url);
    expect(changed.bookmark, isTrue);
    expect(changed.totalCharacters, Int64(8000));
    expect(changed.spineIndex, Int64(4));
    expect(changed.lastPageRead, Int64(1650));
    expect(changed.progress, 0.25);
    expect(changed.updatedAt, novel.lastModified);
    packets.add(update);
    expect(changes(packets, backup), isNull);
    novel
      ..clearChapterIndex()
      ..clearCharacterCount()
      ..progress = 0.5
      ..lastModified = Int64(timestamp + 1500);
    final partial = changes(packets, backup)!.novelChapters.single;
    expect(partial.spineIndex, Int64(4));
    expect(partial.lastPageRead, Int64(1650));
  });

  test('new EPUB bookmarks use the Chimahon extracted volume fallback', () {
    final initial = ChimahonDrivePackets()..add(_packet('snapshot'));
    final novel = initial.toBackup().backupNovels.single;
    final packets = ChimahonDrivePackets();
    final snapshot = packets.changes(
      BackupMihon(backupNovels: [novel]),
      deviceId: 'dart',
      seq: 1,
      createdAt: timestamp,
      isSnapshot: true,
    )!;
    final book = snapshot.novels.single;
    expect(book.source, Int64(-1501));
    expect(book.isLocal, isTrue);
    expect(book.localFolder, novel.id);
    expect(book.url, 'local://${novel.id}');
    expect(snapshot.novelChapters.single.url, '${book.url}/__book__');
    packets.add(snapshot);
    expect(packets.toBackup().backupNovels.single, novel);
  });

  test(
    'partial multi-volume snapshots cannot receive a single EPUB bookmark',
    () {
      final snapshot = _packet('snapshot');
      final local = (ChimahonDrivePackets()..add(snapshot)).toBackup();
      local.backupNovels.single
        ..chapterIndex = 5
        ..lastModified = Int64(timestamp + 1000);
      snapshot.novels.single.totalChapters = Int64(2);
      final packets = ChimahonDrivePackets()..add(snapshot);
      expect(packets.toBackup().backupNovels, isEmpty);
      expect(changes(packets, local), isNull);
    },
  );

  test(
    'missing and invalid volumes cannot turn into new reading positions',
    () {
      final snapshot = _packet('snapshot');
      final known = (ChimahonDrivePackets()..add(snapshot)).toBackup();
      known.backupNovels.single
        ..chapterIndex = 7
        ..lastModified = Int64(timestamp + 2000);

      final missing = snapshot.deepCopy()..novelChapters.clear();
      final packets = ChimahonDrivePackets()..add(missing);
      expect(changes(packets, known), isNull);

      snapshot.novelChapters.single.spineIndex = Int64(1) << 33;
      packets.add(snapshot);
      expect(packets.toBackup().backupNovels, isEmpty);
      expect(changes(packets, known), isNull);
    },
  );

  test(
    'novel links preserve remote category IDs and unresolved references',
    () {
      final snapshot = _packet('snapshot');
      final book = snapshot.novels.single;
      snapshot.novelCategories.add(
        DriveCategoryOp(
          syncId: 'original-id',
          name: 'Books',
          hidden: true,
          flags: Int64(17),
        ),
      );
      snapshot.novelCategoryLinks.add(
        DriveEntryCategoriesOp(
          source: book.source,
          url: book.url,
          categorySyncIds: ['original-id', 'unresolved'],
        ),
      );
      final packets = ChimahonDrivePackets()..add(snapshot);
      final backup = packets.toBackup();
      final novel = backup.backupNovels.single;
      expect(backup.backupNovelCategories.single.id, 'original-id');
      expect(novel.categoryIds, ['original-id']);
      expect(changes(packets, backup), isNull);
      backup.backupNovelCategories.add(
        BackupNovelCategory(id: 'local-id', name: 'Recent', order: Int64(2)),
      );
      novel.categoryIds.add('local-id');
      final update = changes(packets, backup)!;
      final added = update.novelCategories.single;
      expect(added.name, 'Recent');
      expect(
        update.novelCategoryLinks.single.categorySyncIds,
        unorderedEquals(['original-id', 'unresolved', added.syncId]),
      );
      expect(update.novels, isEmpty);
      expect(update.novelChapters, isEmpty);
    },
  );
}
