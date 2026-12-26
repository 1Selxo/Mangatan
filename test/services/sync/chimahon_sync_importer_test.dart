import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:mangayomi/services/anime_seasons.dart';
import 'package:mangayomi/eval/model/m_manga.dart';
import 'package:mangayomi/modules/more/data_and_storage/providers/proto/BackupAnime.pb.dart';
import 'package:mangayomi/modules/more/data_and_storage/providers/proto/BackupEpisode.pb.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/eval/mihon/bridge_protocol.dart';
import 'package:mangayomi/models/category.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/download.dart';
import 'package:mangayomi/models/epub_book_progress.dart';
import 'package:mangayomi/models/history.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/models/track.dart';
import 'package:mangayomi/models/update.dart';
import 'package:mangayomi/modules/more/data_and_storage/providers/proto/BackupCategory.pb.dart';
import 'package:mangayomi/modules/more/data_and_storage/providers/proto/BackupChapter.pb.dart';
import 'package:mangayomi/modules/more/data_and_storage/providers/proto/BackupHistory.pb.dart';
import 'package:mangayomi/modules/more/data_and_storage/providers/proto/BackupManga.pb.dart';
import 'package:mangayomi/modules/more/data_and_storage/providers/proto/BackupMihon.pb.dart';
import 'package:mangayomi/modules/more/data_and_storage/providers/proto/BackupNovel.pb.dart';
import 'package:mangayomi/modules/more/data_and_storage/providers/proto/BackupSource.pb.dart';
import 'package:mangayomi/modules/more/data_and_storage/providers/proto/BackupSourceNovel.pb.dart';
import 'package:mangayomi/modules/more/data_and_storage/providers/proto/BackupTracking.pb.dart';
import 'package:mangayomi/services/sync/chimahon_sync_codec.dart';
import 'package:mangayomi/services/sync/chimahon_drive_packets.dart';
import 'package:mangayomi/services/sync/chimahon_sync_importer.dart';
import 'package:mangayomi/services/sync/chimahon_backup_semantic_diff.dart';
import 'package:mangayomi/services/sync/chimahon_sync_merger.dart';
import 'package:mangayomi/services/sync/chimahon_novel_materializer.dart';
import 'package:mangayomi/services/sync/chimahon_media_sync_selection.dart';
import 'package:mangayomi/services/sync/mihon_backup_exporter.dart';
import 'package:protobuf/protobuf.dart';

void main() {
  test('recognizes Anikku season names when the source omits a number', () {
    expect(recognizeAnimeSeasonNumber('My Series', 'My Series S02', null), 2);
    expect(
      recognizeAnimeSeasonNumber('My Series', 'My Series 2 special', null),
      closeTo(2.97, 0.0001),
    );
    expect(recognizeAnimeSeasonNumber('My Series', 'My Series 2.5', null), 2.5);
    expect(recognizeAnimeSeasonNumber('My Series', 'My Series S01', -2), -2);
  });

  late Directory databaseDirectory;
  late Isar database;

  setUpAll(() async {
    await Isar.initializeIsarCore(
      libraries: {Abi.current(): await _isarLibraryPath()},
    );
  });

  setUp(() async {
    databaseDirectory = await Directory.systemTemp.createTemp(
      'mangatan-chimahon-import-',
    );
    database = await Isar.open(
      [
        MangaSchema,
        ChapterSchema,
        CategorySchema,
        HistorySchema,
        SourceSchema,
        EpubBookProgressSchema,
        DownloadSchema,
        UpdateSchema,
        TrackSchema,
      ],
      directory: databaseDirectory.path,
      name: 'chimahon_sync_importer_test',
    );
  });

  tearDown(() async {
    await database.close(deleteFromDisk: true);
    if (await databaseDirectory.exists()) {
      await databaseDirectory.delete(recursive: true);
    }
  });

  test(
    'Chimahon Drive progress survives Isar and exporting a later local edit',
    () async {
      final packets = ChimahonDrivePackets();
      for (final name in ['snapshot', 'delta']) {
        packets.add(
          ChimahonDrivePackets.decode(
            await File('test/fixtures/chimahon_drive/$name.pb.gz')
                .readAsBytes(),
          ),
        );
      }
      final remote = packets.toBackup();
      const ChimahonSyncImporter().apply(database: database, backup: remote);
      final parents = database.mangas.where().findAllSync();
      final manga = parents.singleWhere((m) => m.itemType == ItemType.manga);
      final anime = parents.singleWhere((m) => m.itemType == ItemType.anime);
      expect(manga.mihonSourceId.toString(), '9007199254740993');
      final chapters = database.chapters.where().findAllSync();
      final chapter = chapters.singleWhere((c) => c.mangaId == manga.id);
      expect(chapter.isRead, isTrue);
      expect(chapter.isBookmarked, isFalse);
      expect(
        chapters.singleWhere((c) => c.mangaId == anime.id).lastPageRead,
        '653210',
      );
      expect(
        database.epubBookProgress.where().findAllSync().single.progress,
        0.625,
      );

      BackupMihon merged() => const ChimahonSyncMerger().merge(
        local: const MihonBackupExporter().export(
          mangas: database.mangas.where().findAllSync(),
          categories: database.categorys.where().findAllSync(),
          chapters: database.chapters.where().findAllSync(),
          histories: database.historys.where().findAllSync(),
          sources: database.sources.where().findAllSync(),
          epubBookProgress: database.epubBookProgress.where().findAllSync(),
          tracks: database.tracks.where().findAllSync(),
        ),
        remote: remote,
        remoteWinsProjectionTies: true,
      );
      expect(
        packets.changes(
          merged(),
          deviceId: 'desktop',
          seq: 1,
          createdAt: 1765432110000,
          isSnapshot: false,
        ),
        isNull,
      );
      database.writeTxnSync(() {
        database.chapters.putSync(
          chapter
            ..isRead = false
            ..isBookmarked = true
            ..lastPageRead = '44'
            ..updatedAt = 1765432110000,
        );
      });
      final delta = packets.changes(
        merged(),
        deviceId: 'desktop',
        seq: 1,
        createdAt: 1765432110000,
        isSnapshot: false,
      )!;
      expect(delta.chapters.single.lastPageRead, Int64(43));
      expect(delta.chapters.single.bookmark, isTrue);
      expect(delta.chapters.single.read, isFalse);
      expect(delta.chapters.single.updatedAt, Int64(1765432110000));
      expect(delta.episodes, isEmpty);
      expect(delta.mangas, isEmpty);
    },
  );

  test(
    'season refresh reuses progress, detaches removals and rejects cycles',
    () async {
      final parent = Manga(
        name: 'Series',
        link: '/series',
        source: 'Fixture',
        sourceId: 7,
        author: null,
        artist: null,
        genre: null,
        imageUrl: null,
        lang: 'en',
        status: Status.ongoing,
        description: null,
        itemType: ItemType.anime,
        animeFetchType: 0,
        favorite: true,
      );
      database.writeTxnSync(() => database.mangas.putSync(parent));
      final ids = await storeAnimeSeasons(database, parent, [
        MManga(name: 'Season 1', link: '/season', seasonNumber: 1),
      ]);
      final season = database.mangas.getSync(ids.single)!;
      database.writeTxnSync(() {
        season.favorite = true;
        database.mangas.putSync(season);
        final chapter = Chapter(
          name: 'Episode',
          url: '/episode',
          mangaId: season.id,
          isRead: true,
          lastPageRead: '123',
        )..manga.value = season;
        database.chapters.putSync(chapter);
        chapter.manga.saveSync();
      });
      expect(
        await storeAnimeSeasons(database, parent, [
          MManga(name: 'Renamed season', link: '/season', seasonNumber: 1),
        ]),
        ids,
      );
      final refreshed = database.mangas.getSync(ids.single)!;
      refreshed.chapters.loadSync();
      expect(refreshed.favorite, true);
      expect(refreshed.chapters.single.lastPageRead, '123');
      await expectLater(
        storeAnimeSeasons(database, refreshed, [
          MManga(name: 'Cycle', link: '/series'),
        ]),
        throwsStateError,
      );
      await storeAnimeSeasons(database, parent, [
        MManga(name: 'Season 2', link: '/second', seasonNumber: 2),
      ]);
      final detached = database.mangas.getSync(ids.single)!;
      expect(detached.animeParentUrl, isNull);
      detached.chapters.loadSync();
      expect(detached.chapters.single.isRead, true);
    },
  );

  test(
    'unfavorited seasons restore with progress and export with their parent',
    () {
      final parent = BackupAnime(
        source: Int64(77),
        url: '/series',
        title: 'Series',
        id: Int64(600),
        fetchType: 0,
        favorite: true,
      );
      final season = BackupAnime(
        source: Int64(77),
        url: '/season',
        title: 'Season 1',
        id: Int64(900),
        parentId: parent.id,
        fetchType: 1,
        favorite: false,
        seasonNumber: 1,
        seasonSourceOrder: Int64.ZERO,
        episodes: [
          BackupEpisode(
            url: '/episode',
            name: 'Episode 1',
            seen: true,
            lastSecondSeen: Int64(123),
          ),
        ],
      );
      final backup = BackupMihon(backupAnime: [season, parent]);
      const importer = ChimahonSyncImporter();
      importer.apply(database: database, backup: backup);
      importer.apply(database: database, backup: backup);
      final entries = database.mangas.where().findAllSync();
      expect(entries, hasLength(2));
      final child = entries.singleWhere((a) => a.link == '/season');
      expect(child.favorite, false);
      expect(child.animeParentUrl, '/series');
      final chapters = database.chapters.where().findAllSync();
      expect(chapters.single.isRead, true);
      final exported = const MihonBackupExporter().export(
        mangas: entries,
        categories: [],
        chapters: chapters,
        histories: [],
        sources: [],
        epubBookProgress: [],
      );
      expect(exported.backupAnime, hasLength(2));
      final exportedParent = exported.backupAnime.singleWhere(
        (a) => a.url == '/series',
      );
      final exportedChild = exported.backupAnime.singleWhere(
        (a) => a.url == '/season',
      );
      expect(exportedChild.parentId, exportedParent.id);
      expect(exportedChild.episodes.single.lastSecondSeen, Int64(123));
      expect(Manga.fromJson(child.toJson()).animeParentUrl, '/series');
    },
  );

  test(
    'a detached non-favorite season loses its local parent but keeps progress',
    () {
      final parent = BackupAnime(
        source: Int64(77),
        url: '/series',
        title: 'Series',
        id: Int64(600),
        fetchType: 0,
        favorite: true,
      );
      final season = BackupAnime(
        source: Int64(77),
        url: '/season',
        title: 'Season',
        id: Int64(900),
        parentId: parent.id,
        favorite: false,
        seasonFlags: Int64(32),
        seasonNumber: 2,
        backgroundUrl: '/old',
        episodes: [
          BackupEpisode(
            url: '/episode',
            name: 'Episode 1.1',
            episodeNumber: 1.1,
            seen: true,
            lastSecondSeen: Int64(123),
          ),
        ],
      );
      final initial = BackupMihon(backupAnime: [parent, season]);
      const importer = ChimahonSyncImporter();
      importer.apply(database: database, backup: initial);
      final childId = database.mangas
          .where()
          .findAllSync()
          .singleWhere((row) => row.link == '/season')
          .id;
      final episodeId = database.chapters.where().findAllSync().single.id;
      final detached = initial.deepCopy();
      detached.backupAnime.last
        ..clearParentId()
        ..clearSeasonFlags()
        ..clearSeasonNumber()
        ..clearBackgroundUrl()
        ..lastModifiedAt = Int64(200)
        ..version = Int64(2);
      for (var iteration = 0; iteration < 2; iteration++) {
        importer.apply(database: database, backup: detached);
        final child = database.mangas.getSync(childId!)!;
        expect(child.animeParentUrl, isNull);
        expect(child.animeFetchType, 1);
        expect(child.seasonFlags, 0);
        expect(child.seasonNumber, -1);
        expect(child.backgroundUrl, isNull);
        expect(child.favorite, isFalse);
        final episode = database.chapters.getSync(episodeId!)!;
        expect(episode.isRead, isTrue);
        expect(episode.lastPageRead, '123');
      }
    },
  );

  test('Kotlin season defaults and fractional episodes survive repeated Isar wire round trips', () {
    final reference = BackupMihon.fromBuffer(
      BackupMihon(
        backupNovelCategories: [
          BackupNovelCategory(id: 'default', name: 'Default', order: Int64(-1)),
        ],
        backupAnimeSources: [
          BackupSource(name: 'Fixture', sourceId: Int64(77)),
        ],
        backupAnime: [
          BackupAnime(
            source: Int64(77),
            url: '/series',
            title: 'Series',
            id: Int64(600),
            fetchType: 0,
            favorite: true,
            version: Int64(9),
            lastModifiedAt: Int64(100),
          ),
          BackupAnime(
            source: Int64(77),
            url: '/season',
            title: 'Season',
            id: Int64(900),
            parentId: Int64(600),
            favorite: false,
            version: Int64(9),
            lastModifiedAt: Int64(100),
            episodes: [
              BackupEpisode(
                url: '/episode',
                name: 'Episode 1.1',
                episodeNumber: 1.1,
                seen: true,
                version: Int64(5),
                lastSecondSeen: Int64(123),
              ),
            ],
          )..unknownFields.mergeVarintField(9999, Int64(42)),
        ],
      ).writeToBuffer(),
    );
    var wire = reference;
    for (var iteration = 0; iteration < 3; iteration++) {
      const ChimahonSyncImporter().apply(database: database, backup: wire);
      final exported = const MihonBackupExporter().export(
        mangas: database.mangas.where().findAllSync(),
        categories: database.categorys.where().findAllSync(),
        chapters: database.chapters.where().findAllSync(),
        histories: database.historys.where().findAllSync(),
        sources: database.sources.where().findAllSync(),
        epubBookProgress: [],
      );
      wire = BackupMihon.fromBuffer(
        const ChimahonSyncMerger()
            .merge(
              local: exported,
              remote: wire,
              remoteWinsProjectionTies: true,
            )
            .writeToBuffer(),
      );
      expect(
        wire == reference,
        isTrue,
        reason: jsonEncode(
          ChimahonBackupSemanticDiff.compare(
            remote: reference,
            proposed: wire,
          ).toSafeJson(),
        ),
      );
      expect(database.mangas.countSync(), 2);
      expect(database.chapters.countSync(), 1);
    }
  });

  test(
    'upserts portable progress without deleting local-only desktop state',
    () async {
      late Manga portable;
      late Manga cached;
      late Manga unexportable;
      late Manga archive;
      late Manga novel;
      late Chapter syncedChapter;
      late Chapter manualChapter;
      late Chapter orphanedManualChapter;
      late History manualHistory;
      late Chapter archiveChapter;
      late Category syncedCategory;
      late Category archiveCategory;
      late Category novelCategory;
      late EpubBookProgress novelProgress;

      database.writeTxnSync(() {
        database.sources.putSync(_source());
        syncedCategory = Category(
          name: 'Learning',
          forItemType: ItemType.manga,
          pos: 9,
          hide: true,
          shouldUpdate: false,
        );
        archiveCategory = Category(
          name: 'Local shelf',
          forItemType: ItemType.manga,
          pos: 10,
        );
        novelCategory = Category(
          name: 'Books',
          forItemType: ItemType.novel,
          pos: 0,
        );
        database.categorys.putAllSync([
          syncedCategory,
          archiveCategory,
          novelCategory,
        ]);

        portable = _manga(
          name: 'Old source title',
          sourceTitle: 'Old source title',
          link: '/portable',
          sourceId: 42,
          categories: [syncedCategory.id!],
          smartUpdateDays: 14,
          customCoverImage: [1, 2, 3],
        );
        cached = _manga(
          name: 'Cached only',
          sourceTitle: 'Cached only',
          link: '/cached',
          sourceId: 42,
          favorite: false,
        );
        unexportable = _manga(
          name: 'Unexportable local copy',
          sourceTitle: 'Unexportable local copy',
          link: '/unexportable',
          sourceId: null,
          categories: [archiveCategory.id!],
        )..source = 'Remote source';
        archive = _manga(
          name: 'Local archive',
          sourceTitle: 'Local archive',
          link: '/portable',
          sourceId: 42,
          categories: [archiveCategory.id!],
          isLocalArchive: true,
        );
        novel = _manga(
          name: 'Local novel',
          sourceTitle: 'Local novel',
          link: '/book.epub',
          sourceId: null,
          categories: [novelCategory.id!],
          itemType: ItemType.novel,
          isLocalArchive: true,
        );
        database.mangas.putAllSync([
          portable,
          cached,
          unexportable,
          archive,
          novel,
        ]);

        syncedChapter = _chapter(
          portable,
          name: 'Old chapter name',
          url: '/chapter-1',
          archivePath: '/downloads/chapter-1.cbz',
        );
        manualChapter =
            _chapter(
                portable,
                name: 'Chapter 2 collision',
                url: '',
                archivePath: r'C:\Users\reader\Books\manual-chapter.cbz',
                isRead: true,
              )
              ..chapterNumber = 2
              ..isBookmarked = true
              ..lastPageRead = '14';
        orphanedManualChapter = _chapter(
          portable,
          name: 'Legacy URL-only local chapter',
          url: '/Users/reader/Books/url-only-local.cbz',
          archivePath: '',
          isRead: true,
        );
        final cachedChapter = _chapter(
          cached,
          name: 'Cached chapter',
          url: '/cached-chapter',
        );
        archiveChapter = _chapter(
          archive,
          name: 'Archive chapter',
          url: '/archive-chapter',
          archivePath: '/archive/book.cbz',
        );
        database.chapters.putAllSync([
          syncedChapter,
          manualChapter,
          orphanedManualChapter,
          cachedChapter,
          archiveChapter,
        ]);
        for (final chapter in [
          syncedChapter,
          manualChapter,
          orphanedManualChapter,
          cachedChapter,
          archiveChapter,
        ]) {
          chapter.manga.saveSync();
        }

        manualHistory = History(
          mangaId: portable.id,
          chapterId: manualChapter.id,
          itemType: ItemType.manga,
          date: '2222',
          readingTimeSeconds: 17,
        )..chapter.value = manualChapter;
        database.historys.putSync(manualHistory);
        manualHistory.chapter.saveSync();

        final download = Download(
          id: 11,
          succeeded: 4,
          failed: 0,
          total: 4,
          isDownload: true,
          isStartDownload: false,
        )..chapter.value = syncedChapter;
        database.downloads.putSync(download);
        download.chapter.saveSync();

        final update = Update(
          id: 12,
          mangaId: portable.id,
          chapterName: syncedChapter.name,
          date: '50',
        )..chapter.value = syncedChapter;
        database.updates.putSync(update);
        update.chapter.saveSync();

        database.tracks.putSync(
          Track(
            id: 13,
            mangaId: portable.id,
            title: portable.name,
            status: TrackStatus.reading,
          ),
        );

        final archiveHistory = History(
          mangaId: archive.id,
          chapterId: archiveChapter.id,
          itemType: ItemType.manga,
          date: '1234',
        )..chapter.value = archiveChapter;
        database.historys.putSync(archiveHistory);
        archiveHistory.chapter.saveSync();

        novelProgress = EpubBookProgress(
          mangaId: novel.id!,
          archivePath: '/books/book.epub',
          title: 'Book title',
          author: 'Author',
          lang: 'ja',
          chapterIndex: 1,
          progress: 0.1,
          characterCount: 100,
          lastModified: 100,
        );
        database.epubBookProgress.putSync(novelProgress);
      });

      final result = const ChimahonSyncImporter().apply(
        database: database,
        backup: BackupMihon(
          backupCategories: [
            BackupCategory(name: 'Learning', order: Int64.ZERO, hidden: true),
          ],
          backupSources: [
            BackupSource(sourceId: Int64(9001), name: 'Remote source'),
          ],
          backupManga: [
            BackupManga(
              source: Int64(9001),
              url: '/portable',
              title: 'Remote source title',
              customTitle: 'Custom display title',
              favorite: true,
              favoriteModifiedAt: Int64(777),
              categories: [Int64.ZERO],
              author: 'Remote author',
              status: 1,
              lastModifiedAt: Int64(200),
              version: Int64(8),
              chapters: [
                BackupChapter(
                  url: '/chapter-1',
                  name: 'Remote chapter name',
                  read: true,
                  bookmark: true,
                  lastPageRead: Int64(7),
                  dateUpload: Int64(150),
                  lastModifiedAt: Int64(200),
                  version: Int64(4),
                ),
                BackupChapter(
                  url: '/chapter-2',
                  name: 'Chapter 2 collision',
                  chapterNumber: 2,
                  lastModifiedAt: Int64(200),
                ),
                BackupChapter(
                  url: '',
                  name: 'Malformed chapter without a portable identity',
                  lastModifiedAt: Int64(200),
                ),
                BackupChapter(
                  url: '/Users/reader/Books/url-only-local.cbz',
                  name: 'Machine-local path from a wire payload',
                  lastModifiedAt: Int64(200),
                ),
              ],
              history: [
                BackupHistory(
                  url: '/chapter-1',
                  lastRead: Int64(300),
                  readDuration: Int64(9000),
                ),
              ],
            ),
            BackupManga(
              source: Int64(9001),
              url: '/unexportable',
              title: 'Now portable',
              favorite: true,
              categories: [Int64.ZERO],
              status: 1,
              lastModifiedAt: Int64(200),
            ),
          ],
          backupNovels: [
            BackupNovel(
              title: 'Book title',
              author: 'Author',
              lang: 'en',
              chapterIndex: 5,
              progress: 0.8,
              characterCount: 900,
              lastModified: Int64(200),
            ),
          ],
        ),
      );

      expect(result.titlesUpdated, 1);
      expect(result.titlesCreated, 1);
      expect(result.chaptersCreated, 1);
      expect(result.chaptersUpdated, 1);
      expect(result.novelsUpdated, 1);

      final restoredPortable = database.mangas.getSync(portable.id!);
      expect(restoredPortable?.name, 'Custom display title');
      expect(restoredPortable?.sourceTitle, 'Remote source title');
      expect(restoredPortable?.author, 'Remote author');
      expect(restoredPortable?.favoriteModifiedAt, 777);
      expect(restoredPortable?.categories, [syncedCategory.id]);
      expect(restoredPortable?.customCoverImage, [1, 2, 3]);
      expect(restoredPortable?.smartUpdateDays, 14);

      final restoredSyncedChapter = database.chapters.getSync(
        syncedChapter.id!,
      );
      expect(restoredSyncedChapter?.name, 'Remote chapter name');
      expect(restoredSyncedChapter?.isRead, isTrue);
      expect(restoredSyncedChapter?.lastPageRead, '8');
      expect(restoredSyncedChapter?.archivePath, '/downloads/chapter-1.cbz');
      final restoredHistory = database.historys
          .filter()
          .mangaIdEqualTo(portable.id)
          .chapterIdEqualTo(syncedChapter.id)
          .findFirstSync();
      expect(restoredHistory?.date, '300000');
      expect(restoredHistory?.readingTimeSeconds, 9);
      expect(
        database.chapters.getSync(manualChapter.id!)?.name,
        'Chapter 2 collision',
      );
      final restoredManualChapter = database.chapters.getSync(
        manualChapter.id!,
      );
      expect(
        restoredManualChapter?.archivePath,
        r'C:\Users\reader\Books\manual-chapter.cbz',
      );
      expect(restoredManualChapter?.url, isEmpty);
      expect(restoredManualChapter?.isRead, isTrue);
      expect(restoredManualChapter?.isBookmarked, isTrue);
      expect(restoredManualChapter?.lastPageRead, '14');
      final restoredOrphanedManualChapter = database.chapters.getSync(
        orphanedManualChapter.id!,
      );
      expect(
        restoredOrphanedManualChapter?.name,
        'Legacy URL-only local chapter',
      );
      expect(restoredOrphanedManualChapter?.isRead, isTrue);
      expect(
        database.chapters
            .filter()
            .mangaIdEqualTo(portable.id)
            .urlEqualTo('/Users/reader/Books/url-only-local.cbz')
            .countSync(),
        1,
      );
      final collidingRemoteChapter = database.chapters
          .filter()
          .mangaIdEqualTo(portable.id)
          .urlEqualTo('/chapter-2')
          .findFirstSync();
      expect(collidingRemoteChapter, isNotNull);
      expect(collidingRemoteChapter?.id, isNot(manualChapter.id));
      expect(collidingRemoteChapter?.name, restoredManualChapter?.name);
      expect(
        collidingRemoteChapter?.chapterNumber,
        restoredManualChapter?.chapterNumber,
      );
      expect(
        database.chapters
            .filter()
            .mangaIdEqualTo(portable.id)
            .urlEqualTo('')
            .countSync(),
        1,
      );
      expect(database.historys.getSync(manualHistory.id!)?.date, '2222');
      expect(
        database.historys.getSync(manualHistory.id!)?.readingTimeSeconds,
        17,
      );

      final restoredDownload = database.downloads.getSync(11)!;
      restoredDownload.chapter.loadSync();
      expect(restoredDownload.chapter.value?.id, syncedChapter.id);
      final restoredUpdate = database.updates.getSync(12)!;
      restoredUpdate.chapter.loadSync();
      expect(restoredUpdate.chapter.value?.id, syncedChapter.id);
      expect(database.tracks.getSync(13)?.mangaId, portable.id);

      expect(database.mangas.getSync(cached.id!)?.name, 'Cached only');
      final restoredUnexportable = database.mangas.getSync(unexportable.id!);
      expect(restoredUnexportable?.sourceId, isNull);
      expect(restoredUnexportable?.categories, [archiveCategory.id]);
      final resolvedRemoteCopy = database.mangas
          .filter()
          .mihonSourceIdEqualTo('9001')
          .linkEqualTo('/unexportable')
          .findFirstSync();
      expect(resolvedRemoteCopy?.sourceId, 42);
      expect(resolvedRemoteCopy?.categories, [syncedCategory.id]);
      expect(database.mangas.getSync(archive.id!)?.categories, [
        archiveCategory.id,
      ]);
      expect(
        database.chapters.getSync(archiveChapter.id!)?.archivePath,
        '/archive/book.cbz',
      );
      expect(
        database.historys.filter().mangaIdEqualTo(archive.id).countSync(),
        1,
      );
      expect(database.mangas.getSync(novel.id!)?.categories, [
        novelCategory.id,
      ]);
      expect(database.categorys.getSync(syncedCategory.id!)?.hide, isTrue);
      expect(
        database.categorys.getSync(syncedCategory.id!)?.shouldUpdate,
        isFalse,
      );

      final restoredProgress = database.epubBookProgress.getSync(
        novelProgress.id!,
      );
      expect(restoredProgress?.chapterIndex, 5);
      expect(restoredProgress?.progress, 0.8);
      expect(restoredProgress?.lang, 'en');
    },
  );

  test(
    'unions matched EPUB categories onto the novel parent without clearing',
    () async {
      late Category localOnlyCategory;
      late Manga parent;
      late Manga unmatchedParent;
      late EpubBookProgress firstBook;
      late EpubBookProgress secondBook;

      database.writeTxnSync(() {
        localOnlyCategory = Category(
          name: 'On this computer',
          forItemType: ItemType.novel,
          pos: 8,
          shouldUpdate: false,
        );
        database.categorys.putSync(localOnlyCategory);
        parent = _manga(
          name: 'Collected novels',
          sourceTitle: 'Collected novels',
          link: '/collected',
          sourceId: null,
          categories: [localOnlyCategory.id!],
          itemType: ItemType.novel,
          isLocalArchive: true,
        );
        unmatchedParent = _manga(
          name: 'Unmatched novels',
          sourceTitle: 'Unmatched novels',
          link: '/unmatched',
          sourceId: null,
          categories: [localOnlyCategory.id!],
          itemType: ItemType.novel,
          isLocalArchive: true,
        );
        database.mangas.putAllSync([parent, unmatchedParent]);
        firstBook = EpubBookProgress(
          mangaId: parent.id!,
          archivePath: '/books/first.epub',
          title: 'First volume',
          author: 'Writer',
        );
        secondBook = EpubBookProgress(
          mangaId: parent.id!,
          archivePath: r'C:\Books\second.epub',
          title: 'Second volume',
          author: 'Writer',
        );
        database.epubBookProgress.putAllSync([
          firstBook,
          secondBook,
          EpubBookProgress(
            mangaId: unmatchedParent.id!,
            archivePath: '/books/local-only.epub',
            title: 'Local-only volume',
          ),
        ]);
      });

      const ChimahonSyncImporter().apply(
        database: database,
        backup: BackupMihon(
          backupNovelCategories: [
            BackupNovelCategory(
              id: 'default',
              name: 'Default',
              order: Int64(-1),
            ),
            BackupNovelCategory(
              id: 'remote-reading',
              name: 'Reading',
              order: Int64(4),
              flags: Int64(9),
            ),
            BackupNovelCategory(
              id: 'remote-study',
              name: 'Study',
              order: Int64(2),
            ),
            BackupNovelCategory(
              id: 'remote-unused',
              name: 'Remote unused',
              order: Int64(6),
            ),
          ],
          backupNovels: [
            BackupNovel(
              title: firstBook.title,
              author: firstBook.author,
              categoryIds: const ['default', 'remote-reading'],
            ),
            BackupNovel(
              title: secondBook.title,
              author: secondBook.author,
              categoryIds: const ['remote-study', 'missing-definition'],
            ),
          ],
        ),
      );

      final novelCategories = database.categorys
          .filter()
          .forItemTypeEqualTo(ItemType.novel)
          .findAllSync();
      final categoriesByName = {
        for (final category in novelCategories) category.name: category,
      };
      expect(categoriesByName, containsPair('Reading', isA<Category>()));
      expect(categoriesByName, containsPair('Study', isA<Category>()));
      expect(categoriesByName, containsPair('Remote unused', isA<Category>()));
      expect(categoriesByName, isNot(contains('Default')));
      expect(categoriesByName['Reading']?.pos, 4);
      expect(categoriesByName['Study']?.pos, 2);
      expect(categoriesByName['Reading']?.shouldUpdate, isNull);
      expect(
        database.mangas.getSync(parent.id!)?.categories,
        unorderedEquals([
          localOnlyCategory.id!,
          categoriesByName['Reading']!.id!,
          categoriesByName['Study']!.id!,
        ]),
      );
      expect(database.mangas.getSync(unmatchedParent.id!)?.categories, [
        localOnlyCategory.id,
      ]);

      // A later payload with only the implicit default category is not a
      // request to discard either local-only or previously imported shelves.
      const ChimahonSyncImporter().apply(
        database: database,
        backup: BackupMihon(
          backupNovels: [
            BackupNovel(
              title: 'First volume',
              author: 'Writer',
              cover: 'a-cover',
              lang: 'ja',
              categoryIds: const ['default'],
            ),
          ],
        ),
      );
      expect(
        database.mangas.getSync(parent.id!)?.categories,
        unorderedEquals([
          localOnlyCategory.id!,
          categoriesByName['Reading']!.id!,
          categoriesByName['Study']!.id!,
        ]),
      );
    },
  );

  test(
    'remote absence preserves a local custom title and category membership',
    () {
      late Category localCategory;
      late Manga manga;
      database.writeTxnSync(() {
        database.sources.putSync(_source());
        localCategory = Category(
          name: 'Local shelf',
          forItemType: ItemType.manga,
          pos: 7,
        );
        database.categorys.putSync(localCategory);
        manga = _manga(
          name: 'My display title',
          sourceTitle: 'Source title',
          link: '/customized',
          sourceId: 42,
          categories: [localCategory.id!],
        );
        database.mangas.putSync(manga);
      });

      const ChimahonSyncImporter().apply(
        database: database,
        backup: BackupMihon(
          // A non-empty category table makes membership authoritative only
          // when this title actually maps at least one category.
          backupCategories: [
            BackupCategory(name: 'Remote shelf', order: Int64.ZERO),
          ],
          backupSources: [
            BackupSource(sourceId: Int64(9001), name: 'Remote source'),
          ],
          backupManga: [
            BackupManga(
              source: Int64(9001),
              url: '/customized',
              title: 'Source title',
              favorite: true,
              categories: [Int64(99)],
            ),
          ],
        ),
      );

      final restored = database.mangas.getSync(manga.id!)!;
      expect(restored.sourceTitle, 'Source title');
      expect(restored.name, 'My display title');
      expect(restored.categories, [localCategory.id]);
    },
  );

  test(
    'non-favorite tombstone keeps a matching local overlay accessible',
    () async {
      late Manga local;
      late Chapter chapter;
      late Chapter manualChapter;
      database.writeTxnSync(() {
        database.sources.putSync(_source());
        local = _manga(
          name: 'Keep metadata',
          sourceTitle: 'Keep metadata',
          link: '/portable',
          sourceId: 42,
        );
        database.mangas.putSync(local);
        chapter = _chapter(
          local,
          name: 'Keep chapter',
          url: '/chapter',
          isRead: true,
        );
        database.chapters.putSync(chapter);
        chapter.manga.saveSync();
        manualChapter = _chapter(
          local,
          name: 'Device-only chapter',
          url: '',
          archivePath: r'C:\Books\device-only.cbz',
          isRead: true,
        );
        database.chapters.putSync(manualChapter);
        manualChapter.manga.saveSync();
        database.tracks.putAllSync([
          Track(
            id: 80,
            mangaId: local.id,
            syncId: 2,
            status: TrackStatus.reading,
          ),
          Track(
            id: 81,
            mangaId: local.id,
            syncId: 4,
            status: TrackStatus.reading,
          ),
        ]);
      });

      const ChimahonSyncImporter().apply(
        database: database,
        backup: BackupMihon(
          backupSources: [
            BackupSource(sourceId: Int64(9001), name: 'Remote source'),
          ],
          backupManga: [
            BackupManga(
              source: Int64(9001),
              url: '/portable',
              title: 'Remote metadata must not replace tombstone target',
              favorite: false,
              favoriteModifiedAt: Int64(800),
            ),
            BackupManga(
              source: Int64(9001),
              url: '/not-local',
              title: 'Do not create cached tombstones',
              favorite: false,
            ),
          ],
        ),
      );

      final restored = database.mangas.getSync(local.id!);
      expect(restored?.favorite, isFalse);
      expect(restored?.hasLocalChapterOverlay, isTrue);
      expect(restored?.favoriteModifiedAt, 800);
      expect(restored?.name, 'Keep metadata');
      expect(database.chapters.getSync(chapter.id!)?.isRead, isTrue);
      expect(database.chapters.getSync(manualChapter.id!)?.isRead, isTrue);
      final visibleLibraryRows = database.mangas
          .filter()
          .group(
            (query) => query
                .favoriteEqualTo(true)
                .or()
                .hasLocalChapterOverlayEqualTo(true),
          )
          .findAllSync();
      expect(visibleLibraryRows.map((manga) => manga.id), contains(local.id));
      expect(database.tracks.getSync(80), isNotNull);
      expect(database.tracks.getSync(81), isNotNull);
      expect(database.mangas.countSync(), 1);
    },
  );

  test(
    'migrated source tombstone hides its downloaded row without deleting it',
    () {
      late Manga oldSourceTitle;
      late Manga replacementTitle;
      late Chapter downloadedChapter;
      database.writeTxnSync(() {
        database.sources.putAllSync([
          _source(),
          Source(
            id: 43,
            name: 'Replacement source',
            lang: 'ja',
            sourceCode: 'installed',
            isAdded: true,
            additionalParams: encodeMihonSourceMetadata(
              sourceId: 9002,
              packageName: 'test.replacement.extension',
            ),
          ),
        ]);
        oldSourceTitle = _manga(
          name: 'Migrated title',
          sourceTitle: 'Migrated title',
          link: '/old-source',
          sourceId: 42,
        )..hasLocalChapterOverlay = true;
        replacementTitle =
            _manga(
                name: 'Migrated title',
                sourceTitle: 'Migrated title',
                link: '/replacement-source',
                sourceId: 43,
              )
              ..source = 'Replacement source'
              ..mihonSourceId = '9002';
        database.mangas.putAllSync([oldSourceTitle, replacementTitle]);

        downloadedChapter = _chapter(
          oldSourceTitle,
          name: 'Downloaded chapter',
          url: '/old-source/chapter-1',
        );
        database.chapters.putSync(downloadedChapter);
        downloadedChapter.manga.saveSync();
        final download = Download(
          id: downloadedChapter.id,
          succeeded: 10,
          failed: 0,
          total: 10,
          isDownload: true,
          isStartDownload: false,
        )..chapter.value = downloadedChapter;
        database.downloads.putSync(download);
        download.chapter.saveSync();
      });

      const ChimahonSyncImporter().apply(
        database: database,
        backup: BackupMihon(
          backupSources: [
            BackupSource(sourceId: Int64(9001), name: 'Remote source'),
            BackupSource(sourceId: Int64(9002), name: 'Replacement source'),
          ],
          backupManga: [
            BackupManga(
              source: Int64(9001),
              url: '/old-source',
              title: 'Migrated title',
              favorite: false,
              favoriteModifiedAt: Int64(800),
            ),
            BackupManga(
              source: Int64(9002),
              url: '/replacement-source',
              title: 'Migrated title',
              favorite: true,
              favoriteModifiedAt: Int64(900),
            ),
          ],
        ),
      );

      final restoredOld = database.mangas.getSync(oldSourceTitle.id!)!;
      final restoredReplacement = database.mangas.getSync(
        replacementTitle.id!,
      )!;
      expect(restoredOld.favorite, isFalse);
      expect(restoredOld.hasLocalChapterOverlay, isFalse);
      expect(restoredOld.isVisibleInLibrary, isFalse);
      expect(restoredReplacement.favorite, isTrue);
      expect(restoredReplacement.isVisibleInLibrary, isTrue);
      expect(database.chapters.getSync(downloadedChapter.id!), isNotNull);
      expect(database.downloads.getSync(downloadedChapter.id!), isNotNull);
      expect(database.mangas.countSync(), 2);
    },
  );

  test(
    'authoritative tombstone keeps an existing row available through history',
    () {
      late Manga cachedTitle;
      late Chapter readChapter;
      late History history;
      database.writeTxnSync(() {
        database.sources.putSync(_source());
        cachedTitle = _manga(
          name: 'Previously favorited title',
          sourceTitle: 'Previously favorited title',
          link: '/history-title',
          sourceId: 42,
        );
        database.mangas.putSync(cachedTitle);
        readChapter = _chapter(
          cachedTitle,
          name: 'Read chapter',
          url: '/history-title/chapter-1',
          isRead: true,
        );
        database.chapters.putSync(readChapter);
        readChapter.manga.saveSync();
        history = History(
          mangaId: cachedTitle.id,
          chapterId: readChapter.id,
          itemType: ItemType.manga,
          date: '700',
        )..chapter.value = readChapter;
        database.historys.putSync(history);
        history.chapter.saveSync();
      });

      const ChimahonSyncImporter().apply(
        database: database,
        backup: BackupMihon(
          backupSources: [
            BackupSource(sourceId: Int64(9001), name: 'Remote source'),
          ],
          backupManga: [
            BackupManga(
              source: Int64(9001),
              url: '/history-title',
              title: 'Previously favorited title',
              favorite: false,
              favoriteModifiedAt: Int64(800),
            ),
          ],
        ),
        authoritativeSelection: ChimahonMediaSyncSelection(
          manga: true,
          anime: false,
          novels: false,
        ),
      );

      final restored = database.mangas.getSync(cachedTitle.id!)!;
      expect(restored.favorite, isFalse);
      expect(restored.isVisibleInLibrary, isFalse);
      expect(database.chapters.getSync(readChapter.id!), isNotNull);
      expect(database.historys.getSync(history.id!), isNotNull);
    },
  );

  test('remote tombstone import does not activate stale cached metadata on the next sync', () {
    late Manga cached;
    database.writeTxnSync(() {
      database.sources.putSync(_source());
      cached = _manga(
        name: 'Cached metadata',
        sourceTitle: 'Cached metadata',
        link: '/cached-tombstone',
        sourceId: 42,
        favorite: false,
      )..updatedAt = 900;
      database.mangas.putSync(cached);
    });

    final uploaded = BackupMihon(
      backupSources: [
        BackupSource(sourceId: Int64(9001), name: 'Remote source'),
      ],
      backupManga: [
        BackupManga(
          source: Int64(9001),
          url: '/cached-tombstone',
          title: 'Cached metadata',
          artist: 'Local artist',
          author: 'Local author',
          description: 'Local description',
          genre: const ['Local genre'],
          status: 1,
          thumbnailUrl: 'local-cover',
          dateAdded: Int64.ZERO,
          favorite: false,
          lastModifiedAt: Int64(800),
          favoriteModifiedAt: Int64(800),
          version: Int64(7),
          initialized: true,
        ),
      ],
    );

    // Before the remote tombstone is imported, this cache row has no local
    // favorite clock and is correctly absent from the sync projection.
    expect(_exportProjection(database).backupManga, isEmpty);

    const ChimahonSyncImporter().apply(database: database, backup: uploaded);
    final imported = database.mangas.getSync(cached.id!)!;
    expect(imported.favorite, isFalse);
    expect(imported.favoriteModifiedAt, 800);
    expect(imported.updatedAt, 900);

    // Merely importing the just-uploaded tombstone makes the cached row
    // exportable. Its pre-existing metadata clock must not manufacture a
    // newer record/version when no local edit occurred after the upload.
    final nextProposal = const ChimahonSyncMerger().merge(
      local: _exportProjection(database),
      remote: uploaded,
    );
    final uploadedManga = uploaded.backupManga.single;
    final proposedManga = nextProposal.backupManga.single;
    final changedFields = _semanticFieldDiffSummary(
      uploadedManga,
      proposedManga,
    );
    final changedValues = <String, String>{
      'lastModifiedAt':
          '${uploadedManga.lastModifiedAt} -> '
          '${proposedManga.lastModifiedAt}',
      'version': '${uploadedManga.version} -> ${proposedManga.version}',
      'viewer':
          '${uploadedManga.hasViewer()}/${uploadedManga.viewer} -> '
          '${proposedManga.hasViewer()}/${proposedManga.viewer}',
      'chapterFlags':
          '${uploadedManga.hasChapterFlags()}/${uploadedManga.chapterFlags} '
          '-> ${proposedManga.hasChapterFlags()}/'
          '${proposedManga.chapterFlags}',
      'updateStrategy':
          '${uploadedManga.hasUpdateStrategy()}/'
          '${uploadedManga.updateStrategy} -> '
          '${proposedManga.hasUpdateStrategy()}/'
          '${proposedManga.updateStrategy}',
      'notes':
          '${uploadedManga.hasNotes()}/${uploadedManga.notes.length} -> '
          '${proposedManga.hasNotes()}/${proposedManga.notes.length}',
    };
    expect(
      changedFields,
      isEmpty,
      reason:
          'A no-edit post-import projection changed these protobuf fields: '
          '$changedFields; values: $changedValues (encoded bytes: '
          '${uploadedManga.writeToBuffer().length} -> '
          '${proposedManga.writeToBuffer().length})',
    );
    expect(proposedManga, uploadedManga);
  });

  test('same-title tombstone with a different URL cannot unfavorite', () {
    database.writeTxnSync(() {
      database.sources.putSync(_source());
    });

    const ChimahonSyncImporter().apply(
      database: database,
      backup: BackupMihon(
        backupSources: [
          BackupSource(sourceId: Int64(9001), name: 'Remote source'),
        ],
        backupManga: [
          BackupManga(
            source: Int64(9001),
            url: '/current-entry',
            title: 'Reused source title',
            favorite: true,
            favoriteModifiedAt: Int64(200),
          ),
          BackupManga(
            source: Int64(9001),
            url: '/older-entry',
            title: 'Reused source title',
            favorite: false,
            favoriteModifiedAt: Int64(100),
          ),
        ],
      ),
    );

    final titles = database.mangas.where().findAllSync();
    expect(titles, hasLength(1));
    expect(titles.single.link, '/current-entry');
    expect(titles.single.favorite, isTrue);
    expect(titles.single.favoriteModifiedAt, 200);
  });

  test('one-to-one anime author drift stays one library entry', () {
    // Chimahon kept its own row without an author; Mangatan has the studio
    // list. The merger pairs them, so repeated syncs never add a second row.
    database.writeTxnSync(() {
      database.sources.putSync(_source());
      database.mangas.putSync(
        _manga(
          name: 'Series',
          sourceTitle: 'Series',
          link: '/series',
          sourceId: 42,
          itemType: ItemType.anime,
        )..mihonSourceId = '9001',
      );
    });
    final remote = BackupMihon(
      backupAnimeSources: [
        BackupSource(sourceId: Int64(9001), name: 'Remote source'),
      ],
      backupAnime: [
        BackupAnime(
          source: Int64(9001),
          url: '/series',
          title: 'Series',
          lastModifiedAt: Int64(100),
          version: Int64(2),
        ),
      ],
    );

    for (var iteration = 0; iteration < 2; iteration++) {
      final local = const MihonBackupExporter().export(
        mangas: database.mangas.where().findAllSync(),
        categories: const [],
        chapters: const [],
        histories: const [],
        sources: database.sources.where().findAllSync(),
        epubBookProgress: const [],
      );
      final merged = const ChimahonSyncMerger().merge(
        local: local,
        remote: remote,
        remoteWinsProjectionTies: true,
      );
      expect(merged.backupAnime, hasLength(1));
      expect(merged.backupAnime.single.hasAuthor(), isFalse);
      const ChimahonSyncImporter().apply(database: database, backup: merged);
      final rows = database.mangas
          .where()
          .findAllSync()
          .where((row) => row.itemType == ItemType.anime)
          .toList();
      expect(rows, hasLength(1));
      expect(rows.single.author, 'Local author');
    }
  });

  group('anime records sharing a source URL fold like Chimahon', () {
    BackupAnime record({
      String? author,
      bool favorite = true,
      int clock = 100,
    }) {
      final value = BackupAnime(
        source: Int64(9001),
        url: '/series',
        title: 'Series',
        favorite: favorite,
        favoriteModifiedAt: Int64(clock),
        lastModifiedAt: Int64(clock),
        version: Int64(2),
      );
      if (author != null) value.author = author;
      return value;
    }

    BackupMihon payload(List<BackupAnime> records) => BackupMihon(
      backupAnimeSources: [
        BackupSource(sourceId: Int64(9001), name: 'Remote source'),
      ],
      backupAnime: records,
    );

    List<Manga> animeRows() => database.mangas
        .where()
        .findAllSync()
        .where((row) => row.itemType == ItemType.anime)
        .toList();

    test('a dormant duplicate row is never revived by its own record', () {
      late Manga library;
      late Manga dormant;
      database.writeTxnSync(() {
        database.sources.putSync(_source());
        library = _manga(
          name: 'Series',
          sourceTitle: 'Series',
          link: '/series',
          sourceId: 42,
          itemType: ItemType.anime,
        )..mihonSourceId = '9001';
        database.mangas.putSync(library);
        dormant = _manga(
          name: 'Series',
          sourceTitle: 'Series',
          link: '/series',
          sourceId: 42,
          favorite: false,
          itemType: ItemType.anime,
        )..mihonSourceId = '9001';
        dormant.author = null;
        database.mangas.putSync(dormant);
      });

      // Chimahon's own row has no author and is in its library; the
      // Mangatan spelling is an older removal record.
      const ChimahonSyncImporter().apply(
        database: database,
        backup: payload([
          record(author: 'Local author', favorite: false, clock: 100),
          record(clock: 200),
        ]),
      );

      expect(animeRows(), hasLength(2));
      expect(database.mangas.getSync(library.id!)!.favorite, isTrue);
      expect(database.mangas.getSync(dormant.id!)!.favorite, isFalse);
    });

    test('two library records without a local row create one row', () {
      database.writeTxnSync(() {
        database.sources.putSync(_source());
      });
      for (var iteration = 0; iteration < 2; iteration++) {
        const ChimahonSyncImporter().apply(
          database: database,
          backup: payload([
            record(author: 'Studio', clock: 100),
            record(clock: 200),
          ]),
        );
        expect(animeRows(), hasLength(1));
        expect(animeRows().single.favorite, isTrue);
      }
    });

    test('a removal applies when every record of the group is removed', () {
      database.writeTxnSync(() {
        database.sources.putSync(_source());
        database.mangas.putSync(
          _manga(
            name: 'Series',
            sourceTitle: 'Series',
            link: '/series',
            sourceId: 42,
            itemType: ItemType.anime,
          )..mihonSourceId = '9001',
        );
      });
      const ChimahonSyncImporter().apply(
        database: database,
        backup: payload([
          record(author: 'Local author', favorite: false, clock: 300),
          record(favorite: false, clock: 200),
        ]),
      );

      expect(animeRows(), hasLength(1));
      expect(animeRows().single.favorite, isFalse);
    });
  });

  test('imports distinct Chimahon manga and chapters which share URLs', () {
    database.writeTxnSync(() {
      database.sources.putSync(_source());
    });

    final result = const ChimahonSyncImporter().apply(
      database: database,
      backup: BackupMihon(
        backupSources: [
          BackupSource(sourceId: Int64(9001), name: 'Remote source'),
        ],
        backupManga: [
          BackupManga(
            source: Int64(9001),
            url: '/shared-title-url',
            title: 'First edition',
            author: 'Author',
            favorite: true,
            chapters: [
              BackupChapter(
                url: '/shared-chapter-url',
                name: 'Chapter one',
                chapterNumber: 1,
              ),
              BackupChapter(
                url: '/shared-chapter-url',
                name: 'Chapter one revised',
                chapterNumber: 1.5,
              ),
            ],
          ),
          BackupManga(
            source: Int64(9001),
            url: '/shared-title-url',
            title: 'Second edition',
            author: 'Author',
            favorite: true,
          ),
        ],
      ),
    );

    expect(result.titlesCreated, 2);
    expect(result.chaptersCreated, 2);
    final titles = database.mangas.where().findAllSync();
    expect(titles, hasLength(2));
    final first = titles.singleWhere(
      (manga) => manga.sourceTitle == 'First edition',
    );
    expect(
      database.chapters
          .filter()
          .mangaIdEqualTo(first.id)
          .urlEqualTo('/shared-chapter-url')
          .countSync(),
      2,
    );
  });

  test(
    'tracking import upserts present rows without deleting absent services',
    () {
      late Manga manga;
      database.writeTxnSync(() {
        database.sources.putSync(_source());
        manga = _manga(
          name: 'Tracked title',
          sourceTitle: 'Tracked title',
          link: '/tracked',
          sourceId: 42,
        );
        database.mangas.putSync(manga);
        database.tracks.putAllSync([
          Track(
            id: 77,
            mangaId: manga.id,
            syncId: 2,
            title: 'Old AniList title',
            mediaId: 1,
            status: TrackStatus.planToRead,
            updatedAt: 1234,
          ),
          Track(
            id: 78,
            mangaId: manga.id,
            syncId: 4,
            title: 'Mangatan Simkl row',
            mediaId: 444,
            status: TrackStatus.reading,
          ),
          Track(
            id: 79,
            mangaId: manga.id,
            syncId: 3,
            title: 'Deleted remote Kitsu row',
            mediaId: 555,
            status: TrackStatus.reading,
          ),
        ]);
      });

      const ChimahonSyncImporter().apply(
        database: database,
        backup: BackupMihon(
          backupSources: [
            BackupSource(sourceId: Int64(9001), name: 'Remote source'),
          ],
          backupManga: [
            BackupManga(
              source: Int64(9001),
              url: '/tracked',
              title: 'Tracked title',
              favorite: true,
              tracking: [
                BackupTracking(
                  syncId: 2,
                  libraryId: Int64(987),
                  mediaId: Int64(654),
                  trackingUrl: 'https://anilist.co/manga/654',
                  title: 'Remote AniList title',
                  lastChapterRead: 12,
                  totalChapters: 20,
                  score: 85,
                  status: 6,
                  startedReadingDate: Int64(1000),
                  finishedReadingDate: Int64(2000),
                  private: true,
                ),
                // Chimahon ID 4 is Shikimori, but the same local ID is Simkl.
                BackupTracking(
                  syncId: 4,
                  mediaId: Int64(999),
                  title: 'Remote Shikimori row',
                  status: 1,
                ),
              ],
            ),
          ],
        ),
      );

      final aniList = database.tracks.getSync(77)!;
      expect(aniList.id, 77);
      expect(aniList.mangaId, manga.id);
      expect(aniList.libraryId, 987);
      expect(aniList.mediaId, 654);
      expect(aniList.title, 'Remote AniList title');
      expect(aniList.lastChapterRead, 12);
      expect(aniList.totalChapter, 20);
      expect(aniList.score, 85);
      expect(aniList.status, TrackStatus.reReading);
      expect(aniList.startedReadingDate, 1000);
      expect(aniList.finishedReadingDate, 2000);
      expect(aniList.trackingUrl, 'https://anilist.co/manga/654');
      expect(aniList.updatedAt, 1234);

      final simkl = database.tracks.getSync(78)!;
      expect(simkl.title, 'Mangatan Simkl row');
      expect(simkl.mediaId, 444);
      final kitsu = database.tracks.getSync(79)!;
      expect(kitsu.title, 'Deleted remote Kitsu row');
      expect(kitsu.mediaId, 555);
      expect(database.tracks.countSync(), 3);
    },
  );

  test(
    'persists and imports empty novel metadata only by retained wire ID',
    () {
      final matchedParent = _manga(
        name: 'Matched empty metadata',
        sourceTitle: '',
        link: '/books/matched-empty.epub',
        sourceId: null,
        itemType: ItemType.novel,
        isLocalArchive: true,
      );
      final legacyParent = _manga(
        name: 'Legacy empty metadata',
        sourceTitle: '',
        link: '/books/legacy-empty.epub',
        sourceId: null,
        itemType: ItemType.novel,
        isLocalArchive: true,
      );
      final matched = EpubBookProgress.forImportedEpub(
        mangaId: 0,
        archivePath: '/books/matched-empty.epub',
        title: '',
      );
      final legacy = EpubBookProgress(
        mangaId: 0,
        archivePath: '/books/legacy-empty.epub',
        title: '',
      );
      final matchedWireId = matched.chimahonId!;
      database.writeTxnSync(() {
        database.mangas.putAllSync([matchedParent, legacyParent]);
        matched.mangaId = matchedParent.id!;
        legacy.mangaId = legacyParent.id!;
        database.epubBookProgress.putAllSync([matched, legacy]);
      });

      final result = const ChimahonSyncImporter().apply(
        database: database,
        backup: BackupMihon(
          backupNovels: [
            BackupNovel(
              id: matchedWireId,
              title: '',
              chapterIndex: 7,
              progress: 0.5,
              characterCount: 321,
              lastModified: Int64(200),
            ),
            BackupNovel(
              id: 'different-empty-book',
              title: '',
              chapterIndex: 9,
              lastModified: Int64(300),
            ),
          ],
        ),
      );

      expect(result.novelsUpdated, 2);
      final persistedMatched = database.epubBookProgress.getSync(matched.id!);
      expect(persistedMatched, isNotNull);
      expect(persistedMatched!.chimahonId, matchedWireId);
      expect(persistedMatched.chapterIndex, 7);
      expect(persistedMatched.progress, 0.5);
      expect(persistedMatched.characterCount, 321);
      final persistedLegacy = database.epubBookProgress.getSync(legacy.id!);
      expect(persistedLegacy, isNotNull);
      expect(persistedLegacy!.chimahonId, isNull);
      expect(persistedLegacy.chapterIndex, 0);

      final cloudParent = database.mangas
          .filter()
          .sourceEqualTo(chimahonCloudNovelSource)
          .findFirstSync();
      expect(cloudParent, isNotNull);
      expect(cloudParent!.favorite, isTrue);
      expect(cloudParent.isLocalArchive, isTrue);
      final cloudProgress = database.epubBookProgress
          .filter()
          .mangaIdEqualTo(cloudParent.id!)
          .findFirstSync();
      expect(cloudProgress, isNotNull);
      expect(cloudProgress!.archivePath, isEmpty);
      expect(cloudProgress.chimahonId, 'different-empty-book');
      expect(cloudProgress.chapterIndex, 9);
      expect(
        database.chapters.filter().mangaIdEqualTo(cloudParent.id).countSync(),
        0,
      );
    },
  );

  test('a Chimahon local favorite appears once and keeps its bookmark across syncs', () {
    const importer = ChimahonSyncImporter();
    const codec = ChimahonSyncCodec();
    final backup = BackupMihon(
      backupNovels: [
        BackupNovel(
          title: 'Imported book',
          author: 'Writer',
          categoryIds: ['reading'],
          chapterIndex: 4,
          progress: 0.75,
          lastModified: Int64(100),
        ),
      ],
      backupNovelCategories: [
        BackupNovelCategory(id: 'reading', name: 'Reading'),
      ],
    );
    final localRow = BackupSourceNovel(
      source: Int64(-1501),
      url: 'local://book-folder',
      title: 'Imported book',
      author: 'Writer',
    ).writeToBuffer();
    backup.unknownFields.mergeLengthDelimitedField(702, localRow);
    final bytes = codec.encode(
      backup,
      format: ChimahonSyncWireFormat.gzipProtobuf,
    );
    final remote = codec.decode(bytes).backup;

    final first = importer.apply(database: database, backup: remote);
    expect(first.novelsUpdated, 1);
    final parent = database.mangas.where().findAllSync().single;
    expect(parent.itemType, ItemType.novel);
    expect(parent.favorite, isTrue);
    expect(parent.name, 'Imported book');
    expect(parent.categories, [
      database.categorys.where().findAllSync().single.id,
    ]);
    final bookmark = database.epubBookProgress.where().findAllSync().single;
    expect(bookmark.mangaId, parent.id);
    expect(bookmark.chapterIndex, 4);
    expect(bookmark.progress, 0.75);
    expect(bookmark.archivePath, isEmpty);

    final merged = const ChimahonSyncMerger().merge(
      local: _exportProjection(database),
      remote: remote,
      remoteWinsProjectionTies: true,
    );
    expect(
      merged.unknownFields.getField(702)!.lengthDelimited.single,
      localRow,
    );
    final repeat = importer.apply(database: database, backup: merged);
    expect(repeat.novelsUpdated, 0);
    expect(database.mangas.where().findAllSync().single.id, parent.id);
    expect(
      database.epubBookProgress.where().findAllSync().single.id,
      bookmark.id,
    );
  });

  test(
    'materializes remote novels idempotently and keeps wire-only statistics',
    () {
      final remote = BackupMihon(
        backupNovelCategories: [
          BackupNovelCategory(id: 'reading', name: 'Reading', order: Int64(3)),
        ],
        backupNovels: [
          BackupNovel(
            title: 'Remote only',
            author: 'Writer',
            categoryIds: const ['reading'],
            chapterIndex: 2,
            progress: 0.25,
            characterCount: 88,
            lastModified: Int64(100),
            stats: [
              BackupNovelStat(
                dateKey: '2026-07-18',
                charactersRead: 500,
                lastStatisticModified: Int64(101),
              ),
            ],
          ),
        ],
      );

      final first = const ChimahonSyncImporter().apply(
        database: database,
        backup: remote,
      );
      final second = const ChimahonSyncImporter().apply(
        database: database,
        backup: remote,
      );

      expect(first.titlesCreated, 1);
      expect(first.novelsUpdated, 1);
      expect(second.titlesCreated, 0);
      expect(second.novelsUpdated, 0);
      final parent = database.mangas
          .filter()
          .sourceEqualTo(chimahonCloudNovelSource)
          .findFirstSync()!;
      final category = database.categorys
          .filter()
          .forItemTypeEqualTo(ItemType.novel)
          .nameEqualTo('Reading')
          .findFirstSync()!;
      expect(parent.categories, [category.id]);
      expect(
        database.chapters.filter().mangaIdEqualTo(parent.id).countSync(),
        0,
      );
      final progress = database.epubBookProgress
          .filter()
          .mangaIdEqualTo(parent.id!)
          .findFirstSync()!;
      expect(progress.archivePath, isEmpty);

      // Mangatan has no local novel-statistics model. The local projection is
      // merged with the authoritative raw/deferred row, preserving statistics
      // and categories instead of inventing lossy local state.
      final projected = _exportProjection(database);
      final merged = const ChimahonSyncMerger().merge(
        local: projected,
        remote: remote,
        remoteWinsProjectionTies: true,
      );
      expect(merged.backupNovels.single.stats.single.charactersRead, 500);
      expect(merged.backupNovels.single.categoryIds, ['reading']);
    },
  );

  test(
    'same-ID cloud cache follows the current account even when it is older',
    () {
      const importer = ChimahonSyncImporter();
      importer.apply(
        database: database,
        backup: BackupMihon(
          backupNovelCategories: [
            BackupNovelCategory(
              id: 'account-a',
              name: 'Account A',
              order: Int64(0),
            ),
          ],
          backupNovels: [
            BackupNovel(
              title: 'Shared Book',
              author: 'Writer',
              categoryIds: const ['account-a'],
              chapterIndex: 9,
              progress: 0.9,
              characterCount: 900,
              lastModified: Int64(900),
            ),
          ],
        ),
      );
      final originalParent = database.mangas
          .filter()
          .sourceEqualTo(chimahonCloudNovelSource)
          .findFirstSync()!;
      final originalProgress = database.epubBookProgress
          .filter()
          .mangaIdEqualTo(originalParent.id!)
          .findFirstSync()!;
      final accountACategory = database.categorys
          .filter()
          .forItemTypeEqualTo(ItemType.novel)
          .nameEqualTo('Account A')
          .findFirstSync()!;

      final accountB = BackupMihon(
        backupNovelCategories: [
          BackupNovelCategory(
            id: 'account-b',
            name: 'Account B',
            order: Int64(0),
          ),
        ],
        backupNovels: [
          BackupNovel(
            title: ' shared book ',
            author: 'WRITER',
            cover: 'b-cover',
            lang: 'en',
            categoryIds: const ['account-b'],
            chapterIndex: 1,
            progress: 0.1,
            characterCount: 100,
            lastModified: Int64(100),
          ),
        ],
      );
      final changed = importer.apply(database: database, backup: accountB);

      final persistedParent = database.mangas.getSync(originalParent.id!)!;
      final persistedProgress = database.epubBookProgress.getSync(
        originalProgress.id!,
      )!;
      final accountBCategory = database.categorys
          .filter()
          .forItemTypeEqualTo(ItemType.novel)
          .nameEqualTo('Account B')
          .findFirstSync()!;
      expect(changed.titlesCreated, 0);
      expect(changed.novelsUpdated, 1);
      expect(persistedProgress.mangaId, originalParent.id);
      expect(persistedProgress.archivePath, isEmpty);
      expect(persistedProgress.chapterIndex, 1);
      expect(persistedProgress.progress, 0.1);
      expect(persistedProgress.characterCount, 100);
      expect(persistedProgress.lastModified, 100);
      expect(persistedProgress.title, ' shared book ');
      expect(persistedProgress.author, 'WRITER');
      expect(persistedProgress.lang, 'en');
      expect(persistedParent.name, ' shared book ');
      expect(persistedParent.sourceTitle, ' shared book ');
      expect(persistedParent.author, 'WRITER');
      expect(persistedParent.imageUrl, 'b-cover');
      expect(persistedParent.lang, 'en');
      expect(persistedParent.updatedAt, 100);
      expect(persistedParent.categories, [accountBCategory.id]);
      expect(persistedParent.categories, isNot(contains(accountACategory.id)));

      final noOp = importer.apply(database: database, backup: accountB);
      expect(noOp.titlesCreated, 0);
      expect(noOp.novelsUpdated, 0);
    },
  );

  test('prunes only stale exact synthetic cloud-only parents', () {
    const importer = ChimahonSyncImporter();
    importer.apply(
      database: database,
      backup: BackupMihon(
        backupNovels: [
          BackupNovel(title: 'Account A book', lastModified: Int64(10)),
        ],
      ),
    );
    final staleParent = database.mangas
        .filter()
        .sourceEqualTo(chimahonCloudNovelSource)
        .findFirstSync()!;

    late Manga mixedParent;
    late Manga chapterParent;
    database.writeTxnSync(() {
      mixedParent = _manga(
        name: 'Mixed recovery state',
        sourceTitle: 'Mixed recovery state',
        link: '${chimahonCloudNovelLinkPrefix}mixed',
        sourceId: null,
        itemType: ItemType.novel,
        isLocalArchive: true,
      )..source = chimahonCloudNovelSource;
      chapterParent = _manga(
        name: 'Unexpected chapter state',
        sourceTitle: 'Unexpected chapter state',
        link: '${chimahonCloudNovelLinkPrefix}chapter',
        sourceId: null,
        itemType: ItemType.novel,
        isLocalArchive: true,
      )..source = chimahonCloudNovelSource;
      database.mangas.putAllSync([mixedParent, chapterParent]);
      database.epubBookProgress.putAllSync([
        EpubBookProgress(
          mangaId: mixedParent.id!,
          archivePath: '',
          title: 'Mixed ghost',
        ),
        EpubBookProgress(
          mangaId: mixedParent.id!,
          archivePath: '/books/real.epub',
          title: 'Real EPUB',
        ),
        EpubBookProgress(
          mangaId: chapterParent.id!,
          archivePath: '',
          title: 'Unexpected chapter',
        ),
      ]);
      final chapter = Chapter(
        mangaId: chapterParent.id!,
        name: 'Unexpected persisted chapter',
      )..manga.value = chapterParent;
      database.chapters.putSync(chapter);
      chapter.manga.saveSync();
    });

    importer.apply(database: database, backup: BackupMihon());

    expect(database.mangas.getSync(staleParent.id!), isNull);
    expect(
      database.epubBookProgress
          .filter()
          .mangaIdEqualTo(staleParent.id!)
          .countSync(),
      0,
    );
    expect(database.mangas.getSync(mixedParent.id!), isNotNull);
    expect(
      database.epubBookProgress
          .filter()
          .mangaIdEqualTo(mixedParent.id!)
          .countSync(),
      2,
    );
    expect(database.mangas.getSync(chapterParent.id!), isNotNull);
  });

  test('repairs local unknown-number aliases and moves chapter links', () {
    late Manga manga;
    late Chapter survivor;
    late Chapter duplicate;
    late History history;
    late Update update;

    database.writeTxnSync(() {
      database.sources.putSync(_source());
      manga = _manga(
        name: 'Sentinel title',
        sourceTitle: 'Sentinel title',
        link: '/sentinel-title',
        sourceId: 42,
      );
      database.mangas.putSync(manga);
      survivor = Chapter(
        id: 500,
        mangaId: manga.id,
        name: 'Chapter 54',
        url: '/chapter-54',
        chapterNumber: 54,
        lastPageRead: '4',
        updatedAt: 100000,
      )..manga.value = manga;
      duplicate = Chapter(
        id: 501,
        mangaId: manga.id,
        name: 'Chapter 54',
        url: '/chapter-54',
        chapterNumber: -1,
        lastPageRead: '5',
        isBookmarked: true,
        updatedAt: 101000,
      )..manga.value = manga;
      database.chapters.putAllSync([survivor, duplicate]);
      survivor.manga.saveSync();
      duplicate.manga.saveSync();

      history = History(
        mangaId: manga.id,
        chapterId: duplicate.id,
        itemType: ItemType.manga,
        date: '101000',
      )..chapter.value = duplicate;
      database.historys.putSync(history);
      history.chapter.saveSync();

      final download = Download(
        id: duplicate.id,
        succeeded: 5,
        failed: 0,
        total: 5,
        isDownload: true,
        isStartDownload: false,
      )..chapter.value = duplicate;
      database.downloads.putSync(download);
      download.chapter.saveSync();

      update = Update(
        mangaId: manga.id,
        chapterName: duplicate.name,
        date: '101000',
      )..chapter.value = duplicate;
      database.updates.putSync(update);
      update.chapter.saveSync();
    });

    const ChimahonSyncImporter().apply(
      database: database,
      backup: BackupMihon(
        backupSources: [
          BackupSource(name: 'Remote source', sourceId: Int64(9001)),
        ],
        backupManga: [
          BackupManga(
            source: Int64(9001),
            url: '/sentinel-title',
            title: 'Sentinel title',
            favorite: true,
            chapters: [
              BackupChapter(
                url: '/chapter-54',
                name: 'Chapter 54',
                chapterNumber: 54,
                lastPageRead: Int64(5),
                bookmark: true,
                lastModifiedAt: Int64(101),
              ),
            ],
          ),
        ],
      ),
    );

    final chapters = database.chapters
        .filter()
        .mangaIdEqualTo(manga.id)
        .urlEqualTo('/chapter-54')
        .findAllSync();
    expect(chapters, hasLength(1));
    expect(chapters.single.id, survivor.id);
    expect(chapters.single.chapterNumber, 54);
    expect(chapters.single.lastPageRead, '6');
    expect(chapters.single.isBookmarked, isTrue);
    expect(database.chapters.getSync(duplicate.id!), isNull);

    final restoredHistory = database.historys.getSync(history.id!)!;
    restoredHistory.chapter.loadSync();
    expect(restoredHistory.chapterId, survivor.id);
    expect(restoredHistory.chapter.value?.id, survivor.id);

    final restoredDownload = database.downloads.getSync(survivor.id!)!;
    restoredDownload.chapter.loadSync();
    expect(restoredDownload.isDownload, isTrue);
    expect(restoredDownload.chapter.value?.id, survivor.id);
    expect(database.downloads.getSync(duplicate.id!), isNull);

    final restoredUpdate = database.updates.getSync(update.id!)!;
    restoredUpdate.chapter.loadSync();
    expect(restoredUpdate.chapter.value?.id, survivor.id);
  });

  test('authoritative download repairs aliases, removes stale rows, and is idempotent', () async {
    late Manga canonical;
    late Manga duplicate;
    late Manga stale;
    late Manga retainedOverlay;
    late Manga disabledAnime;
    late Category localDefault;
    database.writeTxnSync(() {
      database.sources.putSync(_source());
      localDefault = Category(
        name: 'Default',
        forItemType: ItemType.manga,
        pos: 0,
      );
      database.categorys.putSync(localDefault);
      canonical = _manga(
        name: 'Remote title',
        sourceTitle: 'Remote title',
        link: '/remote',
        sourceId: 42,
        categories: [localDefault.id!],
      )..mihonSourceId = '9001';
      duplicate =
          _manga(
              name: 'Remote title',
              sourceTitle: 'Remote title',
              link: '/remote',
              sourceId: null,
              categories: [localDefault.id!],
            )
            ..source = 'Unknown'
            ..mihonSourceId = '9001';
      stale = _manga(
        name: 'Stale',
        sourceTitle: 'Stale',
        link: '/stale',
        sourceId: 42,
      )..mihonSourceId = '9001';
      retainedOverlay = _manga(
        name: 'Local overlay',
        sourceTitle: 'Local overlay',
        link: '/overlay',
        sourceId: 42,
      )..mihonSourceId = '9001';
      disabledAnime = _manga(
        name: 'Local anime',
        sourceTitle: 'Local anime',
        link: '/anime',
        sourceId: 42,
        itemType: ItemType.anime,
      )..mihonSourceId = '9001';
      database.mangas.putAllSync([
        canonical,
        duplicate,
        stale,
        retainedOverlay,
        disabledAnime,
      ]);
      final manual = _chapter(
        retainedOverlay,
        name: 'Manual',
        url: '/manual',
        archivePath: '/device/manual.cbz',
      );
      database.chapters.putSync(manual);
      manual.manga.saveSync();
    });

    final remote = BackupMihon(
      backupSources: [
        BackupSource(sourceId: Int64(9001), name: 'Chimahon source'),
      ],
      backupManga: [
        BackupManga(
          source: Int64(9001),
          url: '/remote',
          title: 'Remote title',
          author: 'Local author',
          favorite: true,
          lastModifiedAt: Int64(100),
        ),
      ],
    );
    const selection = ChimahonMediaSyncSelection(
      manga: true,
      anime: false,
      novels: false,
    );

    final first = const ChimahonSyncImporter().apply(
      database: database,
      backup: remote,
      authoritativeSelection: selection,
    );
    final afterFirst = database.mangas.where().findAllSync();
    final restored = afterFirst.singleWhere((manga) => manga.link == '/remote');
    expect(restored.id, canonical.id);
    expect(restored.mihonSourceId, '9001');
    expect(restored.categories, isEmpty);
    expect(afterFirst.any((manga) => manga.id == duplicate.id), isFalse);
    expect(afterFirst.any((manga) => manga.id == stale.id), isFalse);
    expect(
      afterFirst
          .singleWhere((manga) => manga.id == retainedOverlay.id)
          .favorite,
      isFalse,
    );
    expect(
      afterFirst
          .singleWhere((manga) => manga.id == retainedOverlay.id)
          .categories,
      isEmpty,
    );
    expect(afterFirst.any((manga) => manga.id == disabledAnime.id), isTrue);
    expect(database.categorys.getSync(localDefault.id!), isNull);
    expect(first.duplicatesRepaired, 1);
    expect(first.titlesRemoved, 2);
    expect(first.ambiguousRowsRetained, 1);

    final stableIds = afterFirst.map((manga) => manga.id).toSet();
    final second = const ChimahonSyncImporter().apply(
      database: database,
      backup: remote,
      authoritativeSelection: selection,
    );
    expect(
      database.mangas.where().findAllSync().map((manga) => manga.id).toSet(),
      stableIds,
    );
    expect(second.titlesRemoved, 0);
    expect(second.duplicatesRepaired, 0);
  });
}

BackupMihon _exportProjection(Isar database) =>
    const MihonBackupExporter().export(
      mangas: database.mangas.where().findAllSync(),
      categories: database.categorys.where().findAllSync(),
      chapters: database.chapters.where().findAllSync(),
      histories: database.historys.where().findAllSync(),
      sources: database.sources.where().findAllSync(),
      epubBookProgress: database.epubBookProgress.where().findAllSync(),
      tracks: database.tracks.where().findAllSync(),
    );

Map<String, int> _semanticFieldDiffSummary(
  GeneratedMessage before,
  GeneratedMessage after,
) {
  final result = <String, int>{};

  void record(String path) {
    result.update(path, (count) => count + 1, ifAbsent: () => 1);
  }

  bool scalarEquals(Object? left, Object? right) {
    if (left is List<int> && right is List<int>) {
      if (left.length != right.length) return false;
      for (var index = 0; index < left.length; index++) {
        if (left[index] != right[index]) return false;
      }
      return true;
    }
    return left == right;
  }

  void compare(GeneratedMessage left, GeneratedMessage right, String path) {
    if (left.info_.qualifiedMessageName != right.info_.qualifiedMessageName) {
      record('$path.<messageType>');
      return;
    }
    final fields = left.info_.fieldInfo.values.toList()
      ..sort((a, b) => a.tagNumber.compareTo(b.tagNumber));
    for (final field in fields) {
      final fieldPath = '$path.${field.name}';
      final leftValue = left.getField(field.tagNumber);
      final rightValue = right.getField(field.tagNumber);
      if (field.isRepeated) {
        final leftList = leftValue as List;
        final rightList = rightValue as List;
        if (leftList.length != rightList.length) {
          record('$fieldPath.length');
        }
        final sharedLength = leftList.length < rightList.length
            ? leftList.length
            : rightList.length;
        for (var index = 0; index < sharedLength; index++) {
          final leftElement = leftList[index];
          final rightElement = rightList[index];
          if (leftElement is GeneratedMessage &&
              rightElement is GeneratedMessage) {
            compare(leftElement, rightElement, '$fieldPath[*]');
          } else if (!scalarEquals(leftElement, rightElement)) {
            record('$fieldPath[*]');
          }
        }
        continue;
      }

      final leftPresent = left.hasField(field.tagNumber);
      final rightPresent = right.hasField(field.tagNumber);
      if (leftPresent != rightPresent) record('$fieldPath.<presence>');
      if (!leftPresent || !rightPresent) continue;
      if (leftValue is GeneratedMessage && rightValue is GeneratedMessage) {
        compare(leftValue, rightValue, fieldPath);
      } else if (!scalarEquals(leftValue, rightValue)) {
        record(fieldPath);
      }
    }
  }

  compare(before, after, before.info_.qualifiedMessageName);
  return Map.fromEntries(
    result.entries.toList()
      ..sort((left, right) => left.key.compareTo(right.key)),
  );
}

Source _source() => Source(
  id: 42,
  name: 'Remote source',
  lang: 'ja',
  sourceCode: 'installed',
  isAdded: true,
  additionalParams: encodeMihonSourceMetadata(
    sourceId: 9001,
    packageName: 'test.extension',
  ),
);

Manga _manga({
  required String name,
  required String sourceTitle,
  required String link,
  required int? sourceId,
  bool favorite = true,
  List<int>? categories,
  ItemType itemType = ItemType.manga,
  bool isLocalArchive = false,
  int? smartUpdateDays,
  List<int>? customCoverImage,
}) => Manga(
  source: sourceId == null ? 'Local' : 'Remote source',
  sourceId: sourceId,
  author: 'Local author',
  artist: 'Local artist',
  genre: const ['Local genre'],
  imageUrl: 'local-cover',
  lang: 'ja',
  link: link,
  name: name,
  sourceTitle: sourceTitle,
  status: Status.ongoing,
  description: 'Local description',
  favorite: favorite,
  categories: categories,
  itemType: itemType,
  isLocalArchive: isLocalArchive,
  smartUpdateDays: smartUpdateDays,
  customCoverImage: customCoverImage,
);

Chapter _chapter(
  Manga manga, {
  required String name,
  required String url,
  String archivePath = '',
  bool isRead = false,
}) => Chapter(
  mangaId: manga.id,
  name: name,
  url: url,
  archivePath: archivePath,
  isRead: isRead,
)..manga.value = manga;

Future<String> _isarLibraryPath() async {
  final packageConfig = File(
    '${Directory.current.path}/.dart_tool/package_config.json',
  );
  final config = jsonDecode(await packageConfig.readAsString());
  final packages = (config['packages'] as List).cast<Map<String, dynamic>>();
  final package = packages
      .where((entry) => entry['name'] == 'isar_community_flutter_libs')
      .firstOrNull;
  if (package == null) {
    throw StateError('Could not locate isar_community_flutter_libs');
  }
  final rootUri = Uri.parse(package['rootUri'] as String);
  final packageDirectory = Directory.fromUri(
    rootUri.isAbsolute ? rootUri : packageConfig.parent.uri.resolveUri(rootUri),
  );
  if (Platform.isMacOS) {
    return '${packageDirectory.path}/macos/libisar.dylib';
  }
  if (Platform.isLinux) {
    return '${packageDirectory.path}/linux/libisar.so';
  }
  if (Platform.isWindows) {
    return '${packageDirectory.path}/windows/libisar.dll';
  }
  throw UnsupportedError('Isar test is unsupported on this platform');
}
