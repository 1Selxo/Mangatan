import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/models/category.dart';
import 'package:mangayomi/models/changed.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/history.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/models/sync_preference.dart';
import 'package:mangayomi/models/track.dart';
import 'package:mangayomi/models/update.dart';
import 'package:mangayomi/repositories/db.dart';
import 'package:mangayomi/repositories/db_write_queue.dart';
import 'package:mangayomi/services/sync/sync_change_collector.dart';
import 'package:mangayomi/services/sync/sync_entity_applier.dart';
import 'package:mangayomi_sync/mangayomi_sync.dart';

import '../../test_utils/isar_library.dart';

void main() {
  late Directory dir;
  late SyncEntityApplier applier;

  setUpAll(() async {
    await Isar.initializeIsarCore(
      libraries: {Abi.current(): await isarTestLibraryPath()},
    );
  });

  setUp(() async {
    dbWriteQueue.reset();
    applier = SyncEntityApplier();
    dir = await Directory.systemTemp.createTemp('sync_entities');
    isar = await Isar.open(
      [
        MangaSchema,
        CategorySchema,
        ChangedPartSchema,
        ChapterSchema,
        TrackSchema,
        HistorySchema,
        UpdateSchema,
        SettingsSchema,
        SourceSchema,
      ],
      directory: dir.path,
      name: 'sync_entities_${dir.path.hashCode}',
    );
    isar.writeTxnSync(() => isar.settings.putSync(Settings()));
  });

  tearDown(() async {
    await isar.close(deleteFromDisk: true);
    await dir.delete(recursive: true);
  });

  Map<String, dynamic> title(
    int id, {
    String source = 'A',
    String link = '/title',
  }) => {
    'clientId': id,
    'itemType': 'MANGA',
    'name': 'Title $id',
    'source': source,
    'link': link,
    'updatedAt': 10,
  };

  Map<String, dynamic> chapter(int id, int parent, {String url = '/chapter'}) =>
      {
        'clientId': id,
        'mangaClientId': parent,
        'name': 'Chapter $id',
        'url': url,
        'updatedAt': 10,
      };

  Map<String, dynamic> history(int id, int parent, int chapter) => {
    'clientId': id,
    'mangaClientId': parent,
    'chapterClientId': chapter,
    'itemType': 'MANGA',
    'updatedAt': 10,
  };

  test(
    'repeated tombstones target sync IDs only in every collection',
    () async {
      isar.writeTxnSync(() {
        for (final (id, clientId) in [(1, 200), (2, 1)]) {
          isar.mangas.putSync(
            Manga(
              id: id,
              clientId: clientId,
              source: 'A',
              author: '',
              artist: '',
              genre: [],
              imageUrl: '',
              lang: 'ja',
              link: '/$id',
              name: 'Title',
              status: Status.unknown,
              description: '',
              sourceId: null,
            ),
          );
          isar.categorys.putSync(
            Category(
              id: id,
              clientId: clientId,
              name: 'C',
              forItemType: ItemType.manga,
            ),
          );
          isar.chapters.putSync(
            Chapter(id: id, clientId: clientId, mangaId: id, name: 'Chapter'),
          );
          isar.historys.putSync(
            History(
              id: id,
              clientId: clientId,
              chapterId: id,
              mangaId: id,
              itemType: ItemType.manga,
              date: '1',
            ),
          );
          isar.tracks.putSync(
            Track(
              id: id,
              clientId: clientId,
              mangaId: id,
              status: TrackStatus.reading,
            ),
          );
          isar.updates.putSync(
            Update(
              id: id,
              clientId: clientId,
              mangaId: id,
              chapterName: 'Chapter',
              date: '2',
            ),
          );
        }
      });
      for (var i = 0; i < 2; i++) {
        await applier.apply({
          'tombstones': {
            for (final entity in [
              'manga',
              'categories',
              'chapters',
              'histories',
              'tracks',
              'updates',
            ])
              entity: [1],
          },
        });
        expect(isar.mangas.where().findAllSync().single.clientId, 200);
        expect(isar.categorys.where().findAllSync().single.clientId, 200);
        expect(isar.chapters.where().findAllSync().single.clientId, 200);
        expect(isar.historys.where().findAllSync().single.clientId, 200);
        expect(isar.tracks.where().findAllSync().single.clientId, 200);
        expect(isar.updates.where().findAllSync().single.clientId, 200);
      }
    },
  );

  test('natural keys match the server and require non-empty links', () async {
    final response = {
      'manga': [
        title(10),
        title(20, source: 'B'),
        title(30, link: ''),
        title(40, link: ''),
      ],
      'chapters': [
        chapter(100, 10),
        chapter(200, 20),
        chapter(300, 10, url: ''),
        chapter(400, 10, url: ''),
      ],
    };
    await applier.apply(response);
    await applier.apply(response);
    expect(isar.mangas.countSync(), 4);
    expect(isar.chapters.countSync(), 4);
    final entries = isar.chapters.where().findAllSync();
    expect(entries.map((c) => c.manga.value?.clientId), [10, 20, 10, 10]);
    expect(
      entries.every((c) => c.isRead == false && c.isBookmarked == false),
      isTrue,
    );
  });

  test(
    'newer local content adopts canonical IDs before applying children',
    () async {
      await applier.apply({
        'manga': [title(10)..['updatedAt'] = 20],
        'chapters': [
          chapter(100, 10)
            ..['updatedAt'] = 20
            ..['isRead'] = true,
        ],
      });
      await applier.apply({
        'manga': [title(20)],
        'chapters': [chapter(200, 20)],
        'histories': [history(400, 20, 200)],
      });
      final manga = isar.mangas.where().findAllSync().single;
      expect(manga.clientId, 20);
      expect(manga.name, 'Title 10');
      final page = isar.chapters.where().findAllSync().single;
      expect(page.clientId, 200);
      expect(page.isRead, isTrue);
      final row = isar.historys.where().findAllSync().single;
      expect(row.mangaId, manga.id);
      expect(row.chapter.value?.id, page.id);
    },
  );

  test(
    'history uses local IDs on export and skips cross-title links',
    () async {
      await applier.apply({
        'manga': [title(10), title(20, link: '/other')],
        'chapters': [chapter(2, 10), chapter(30, 20)],
        'histories': [history(400, 20, 30), history(401, 10, 30)],
      });
      expect(isar.historys.countSync(), 1);
      final local = isar.chapters.where().clientIdEqualTo(30).findFirstSync()!;
      expect(local.id, 2);
      isar.writeTxnSync(() {
        isar.historys.putSync(
          History(
            clientId: 402,
            itemType: ItemType.manga,
            mangaId: 1,
            chapterId: local.id,
            date: '123',
          ),
        );
        isar.categorys.putSync(
          Category(clientId: 403, name: 'C', forItemType: ItemType.manga),
        );
      });
      final rows = ChangedRows.collectAll(forcedUpdatedAt: 100);
      expect(rows.histories.single['chapterClientId'], 30);
      expect(rows.categories.single['updatedAt'], 100);
    },
  );

  test(
    'updates link by chapter name within a title and clear stale links',
    () async {
      await applier.apply({
        'manga': [title(10), title(20, link: '/other')],
        'chapters': [
          chapter(100, 10, url: ''),
          chapter(200, 20)..['name'] = 'Target',
          chapter(300, 10)..['name'] = 'Target',
        ],
        'updates': [
          {
            'clientId': 400,
            'mangaClientId': 10,
            'chapterName': 'Target',
            'updatedAt': 20,
          },
        ],
      });
      expect(
        isar.updates.where().findFirstSync()!.chapter.value?.clientId,
        300,
      );
      await applier.apply({
        'updates': [
          {
            'clientId': 400,
            'mangaClientId': 10,
            'chapterName': 'Missing',
            'updatedAt': 30,
          },
        ],
      });
      expect(isar.updates.where().findFirstSync()!.chapter.value, isNull);
    },
  );

  test(
    'valid numeric wire values do not roll back the rest of a page',
    () async {
      await applier.apply({
        'manga': [title(10)..['lastRead'] = 100.0],
        'chapters': [chapter(100, 10)..['dateUpload'] = 200.0],
        'histories': [history(400, 10, 100)..['date'] = 300.0],
        'tracks': [
          {
            'clientId': 500,
            'mangaClientId': 10,
            'itemType': 'MANGA',
            'lastChapterRead': 3.5,
            'updatedAt': 20,
          },
          {
            'clientId': 501,
            'mangaClientId': 10,
            'itemType': 'MANGA',
            'score': 4.0,
            'updatedAt': 20,
          },
        ],
      });
      expect(isar.mangas.where().findFirstSync()!.lastRead, 100);
      expect(isar.chapters.where().findFirstSync()!.dateUpload, '200');
      expect(isar.historys.where().findFirstSync()!.date, '300');
      final tracks = isar.tracks.where().findAllSync();
      expect(tracks.length, 2);
      expect(tracks.first.lastChapterRead, 3);
      expect(tracks.last.score, 4);
    },
  );
  test(
    'independent host cursors preserve early rows until parents arrive',
    () async {
      final host = SyncEngine(MemorySyncStore(), pageSize: 1);
      host.handle({
        'since': 0,
        'categories': [
          for (final id in [1000, 1001])
            {
              'clientId': id,
              'name': 'C$id',
              'forItemType': 'MANGA',
              'updatedAt': 10,
            },
        ],
        'manga': [
          title(10)..['categoryClientIds'] = [1001],
          title(20, link: '/other'),
        ],
        'chapters': [chapter(100, 20), chapter(200, 10)],
        'histories': [history(400, 10, 200), history(401, 20, 100)],
        'tracks': [
          for (final parent in [20, 10])
            {
              'clientId': parent + 500,
              'mangaClientId': parent,
              'syncId': 1,
              'itemType': 'MANGA',
              'updatedAt': 10,
            },
        ],
        'updates': [
          {
            'clientId': 600,
            'mangaClientId': 10,
            'chapterName': 'Chapter 200',
            'updatedAt': 10,
          },
          {
            'clientId': 601,
            'mangaClientId': 20,
            'chapterName': 'Chapter 100',
            'updatedAt': 10,
          },
        ],
      });
      final first = host.handle({'since': 0});
      expect(first['hasMore'], isTrue);
      await applier.apply(first);
      final last = host.handle({'since': 0, 'cursors': first['cursors']});
      expect(last['hasMore'], isFalse);
      await applier.apply(last);
      final category = isar.categorys
          .where()
          .clientIdEqualTo(1001)
          .findFirstSync()!;
      expect(
        isar.mangas.where().clientIdEqualTo(10).findFirstSync()!.categories,
        [category.id],
      );
      expect(isar.chapters.countSync(), 2);
      expect(isar.tracks.countSync(), 2);
      expect(
        isar.historys.where().findAllSync().map(
          (row) => row.chapter.value?.clientId,
        ),
        [200, 100],
      );
      expect(
        isar.updates.where().findAllSync().map(
          (row) => row.chapter.value?.clientId,
        ),
        [200, 100],
      );
    },
  );

  test(
    'a tombstone cancels a deferred row before its parent arrives',
    () async {
      await applier.apply({
        'chapters': [chapter(100, 10)],
        'hasMore': true,
      });
      await applier.apply({
        'tombstones': {
          'chapters': [100],
        },
        'hasMore': true,
      });
      await applier.apply({
        'manga': [title(10)],
      });
      expect(isar.chapters.countSync(), 0);
    },
  );

  test(
    'incremental upload includes edits made while the host was replying',
    () async {
      await applier.apply({
        'manga': [
          title(10)..['updatedAt'] = 14,
          title(20, link: '/edit')..['updatedAt'] = 16,
        ],
      });
      void remove(int id) => isar.changedParts.putSync(
        ChangedPart(
          actionType: ActionType.removeItem,
          clientId: id,
          isarId: id,
          clientDate: 12,
          data: '{}',
        ),
      );
      isar.writeTxnSync(() => remove(101));

      final snapshot = ChangedRows.collect(
        SyncPreference(since: 30, lastSync: 15),
      );
      expect(snapshot.manga.single['clientId'], 20);
      expect(snapshot.deleted?['manga'], [101]);
      isar.writeTxnSync(() => remove(102));
      await snapshot.clearUploaded();
      expect(isar.changedParts.where().findAllSync().single.clientId, 102);
    },
  );

  test(
    'duplicate chapter names ignore read order when linking updates',
    () async {
      await applier.apply({
        'manga': [title(10)],
        'chapters': [
          chapter(100, 10, url: '/first')
            ..['name'] = 'Same'
            ..['isRead'] = true,
          chapter(200, 10, url: '/later')
            ..['name'] = 'Same'
            ..['isRead'] = false,
        ],
        'updates': [
          {
            'clientId': 400,
            'mangaClientId': 10,
            'chapterName': 'Same',
            'updatedAt': 10,
          },
        ],
      });
      expect(
        isar.updates.where().findFirstSync()!.chapter.value?.clientId,
        100,
      );
    },
  );
}
