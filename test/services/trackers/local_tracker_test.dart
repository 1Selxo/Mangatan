import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/models/changed.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/download.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/oauth.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/models/sync_preference.dart';
import 'package:mangayomi/models/track.dart';
import 'package:mangayomi/models/track_preference.dart';
import 'package:mangayomi/providers/track_providers.dart';
import 'package:mangayomi/repositories/db.dart';
import 'package:mangayomi/repositories/db_write_queue.dart';
import 'package:mangayomi/repositories/manga_repository.dart';
import 'package:mangayomi/repositories/track_repository.dart';
import 'package:mangayomi/services/sync/chimahon_tracking_adapter.dart';
import 'package:mangayomi/services/trackers/local_tracker.dart';

import '../../test_utils/isar_library.dart';

Manga _manga(String name, {Status status = Status.ongoing}) => Manga(
  source: 'test',
  author: '',
  artist: '',
  genre: const [],
  imageUrl: 'https://example.org/$name.jpg',
  lang: 'en',
  link: '/$name',
  name: name,
  status: status,
  description: '',
  sourceId: 1,
);

void main() {
  group('series length', () {
    test('is the chapter count once the series is finished', () {
      expect(localSeriesLength(Status.completed, 42), 42);
      expect(localSeriesLength(Status.publishingFinished, 12), 12);
    });

    test('is unknown while it still runs, so progress is not capped', () {
      expect(localSeriesLength(Status.ongoing, 42), 0);
      expect(localSeriesLength(Status.onHiatus, 42), 0);
      expect(localSeriesLength(Status.unknown, 42), 0);
    });
  });

  group('dates', () {
    Track track({
      TrackStatus status = TrackStatus.reading,
      int read = 0,
      int started = 0,
      int finished = 0,
    }) => Track(
      status: status,
      lastChapterRead: read,
      startedReadingDate: started,
      finishedReadingDate: finished,
    );

    test('nothing read and nothing finished leaves both empty', () {
      final t = stampLocalTrackDates(
        track(status: TrackStatus.planToRead),
        1000,
      );
      expect(t.startedReadingDate, 0);
      expect(t.finishedReadingDate, 0);
    });

    test('the first chapter counted starts it', () {
      final t = stampLocalTrackDates(track(read: 1), 1000);
      expect(t.startedReadingDate, 1000);
      expect(t.finishedReadingDate, 0);
    });

    test('completing it finishes it, and starts it if it never was', () {
      final t = stampLocalTrackDates(
        track(status: TrackStatus.completed),
        1000,
      );
      expect(t.startedReadingDate, 1000);
      expect(t.finishedReadingDate, 1000);
    });

    test('a date already set is kept', () {
      final t = stampLocalTrackDates(
        track(status: TrackStatus.completed, read: 5, started: 7, finished: 9),
        1000,
      );
      expect(t.startedReadingDate, 7);
      expect(t.finishedReadingDate, 9);
    });
  });

  test('statuses follow the kind', () {
    expect(localTrackStatuses(true), contains(TrackStatus.reading));
    expect(localTrackStatuses(true), contains(TrackStatus.reReading));
    expect(localTrackStatuses(true), isNot(contains(TrackStatus.watching)));
    expect(localTrackStatuses(false), contains(TrackStatus.watching));
    expect(localTrackStatuses(false), contains(TrackStatus.planToWatch));
    expect(localTrackStatuses(false), isNot(contains(TrackStatus.reading)));
  });

  test('a new entry points at the series and is planned', () {
    final manga = _manga('Finished', status: Status.completed)
      ..id = 7
      ..itemType = ItemType.novel;
    final track = newLocalTrack(manga, 30);
    expect(track.syncId, TrackerProviders.local.syncId);
    expect(track.mangaId, 7);
    expect(track.mediaId, 7);
    expect(track.title, 'Finished');
    expect(track.totalChapter, 30);
    expect(track.itemType, ItemType.novel);
    // A novel is read, not watched.
    expect(track.status, TrackStatus.planToRead);

    final anime = _manga('Show')
      ..id = 8
      ..itemType = ItemType.anime;
    expect(newLocalTrack(anime, 3).status, TrackStatus.planToWatch);
    expect(newLocalTrack(anime, 3).totalChapter, 0);
  });

  test('the library shows an entry with its series id and cover', () {
    final search = localTrackSearch(
      Track(
        mangaId: 7,
        syncId: TrackerProviders.local.syncId,
        title: 'T',
        status: TrackStatus.onHold,
        lastChapterRead: 3,
        totalChapter: 10,
        score: 0,
      ),
      'cover.jpg',
    );
    expect(search.mediaId, 7);
    expect(search.coverUrl, 'cover.jpg');
    expect(search.status, 'onHold');
    // No score given is not a score of 0.
    expect(search.score, isNull);
  });

  group('database', () {
    late Directory directory;

    setUpAll(() async {
      await Isar.initializeIsarCore(
        libraries: {Abi.current(): await isarTestLibraryPath()},
      );
    });

    setUp(() async {
      dbWriteQueue.reset();
      directory = Directory.systemTemp.createTempSync('local_tracker');
      isar = await Isar.open(
        [
          MangaSchema,
          ChapterSchema,
          SettingsSchema,
          SourceSchema,
          DownloadSchema,
          TrackSchema,
          TrackPreferenceSchema,
          SyncPreferenceSchema,
          ChangedPartSchema,
        ],
        directory: directory.path,
        name: 'local_tracker_${directory.path.hashCode}',
      );
    });

    tearDown(() async {
      await isar.close(deleteFromDisk: true);
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });

    test(
      'simultaneous local matches retain one row and one sync identity',
      () async {
        final manga = _manga('Local');
        isar.writeTxnSync(() => isar.mangas.putSync(manga));
        final a = newLocalTrack(manga, 0)..clientId = 701;
        final b = newLocalTrack(manga, 0)..lastChapterRead = 2;
        await Future.wait([trackRepository.save(a), trackRepository.save(b)]);
        final row = isar.tracks.where().findAllSync().single;
        expect(row.id, a.id);
        expect(row.clientId, 701);
        expect(row.mediaId, manga.id);
        expect(row.lastChapterRead, 2);
      },
    );

    test(
      'late updates cannot replace a newer match or revive a removed tracker',
      () async {
        final manga = _manga('Match');
        isar.writeTxnSync(() {
          isar.mangas.putSync(manga);
          isar.syncPreferences.putSync(SyncPreference(syncId: 1, syncOn: true));
        });
        Track match(int mediaId) => Track(
          mangaId: manga.id,
          mediaId: mediaId,
          syncId: 1,
          status: TrackStatus.reading,
        );
        final initial = match(manga.id!)..clientId = 702;
        await trackRepository.save(initial);
        final selected = match(1001);
        await trackRepository.save(selected);
        expect(selected.id, initial.id);
        expect(selected.clientId, 702);
        await trackRepository.save(initial);
        await trackRepository.delete(initial);
        final saved = isar.tracks.where().findAllSync().single;
        expect(saved.mediaId, 1001);
        final stale = Track.fromJson(saved.toJson())
          ..updatedAt = 0
          ..score = 9;
        await trackRepository.save(stale, refreshOnly: true);
        expect(isar.tracks.getSync(selected.id!)!.score, isNull);

        final container = ProviderContainer();
        addTearDown(container.dispose);
        final notifier = container.read(tracksProvider(syncId: 1).notifier);
        await notifier.deleteTrackManga(selected);
        await trackRepository.save(stale);
        expect(isar.tracks.countSync(), 0);
        final removal = isar.changedParts.where().findAllSync().single;
        expect(removal.clientId, 702);
        expect(removal.actionType, ActionType.removeTrack);
        final marker = ChimahonTrackingDeletionMarker.tryDecode(removal.data)!;
        expect(marker.mangaId, manga.id);
        expect(marker.syncId, 1);
      },
    );

    test(
      'concurrent token renewals share one result and retain the account',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final provider = tracksProvider(syncId: 1);
        container.listen(provider, (_, _) {});
        final notifier = container.read(provider.notifier);
        notifier.login(
          TrackPreference(
            syncId: 1,
            username: 'User',
            displayName: 'Name',
            oAuth: 'before',
            prefs: 'keep',
          ),
        );
        final response = Completer<OAuth?>();
        var attempts = 0;
        Future<OAuth?> fetch() {
          attempts++;
          return response.future;
        }

        final a = notifier.refreshSession(fetch);
        final b = notifier.refreshSession(fetch);
        expect(attempts, 1);
        response.complete(OAuth(accessToken: 'after', expiresIn: 200));
        expect((await a)?.accessToken, 'after');
        expect((await b)?.accessToken, 'after');
        notifier.setRefreshing(false);
        await dbWriteQueue.run(() {});
        final stored = isar.trackPreferences.getSync(1)!;
        expect(jsonDecode(stored.oAuth!)['access_token'], 'after');
        expect(stored.displayName, 'Name');
        expect(stored.prefs, 'keep');
        expect(stored.refreshing, isFalse);
        expect(container.read(provider)?.oAuth, stored.oAuth);
      },
    );

    test(
      'failed renewal can retry and a late reply cannot undo logout',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final provider = tracksProvider(syncId: 1);
        container.listen(provider, (_, _) {});
        final notifier = container.read(provider.notifier);
        notifier.login(TrackPreference(syncId: 1, oAuth: 'stored'));
        await expectLater(
          notifier.refreshSession(() async => throw StateError('offline')),
          throwsStateError,
        );
        await dbWriteQueue.run(() {});
        expect(isar.trackPreferences.getSync(1)?.oAuth, 'stored');
        expect(isar.trackPreferences.getSync(1)?.refreshing, isFalse);
        final response = Completer<OAuth?>();
        final pending = notifier.refreshSession(() => response.future);
        notifier.logout();
        response.complete(OAuth(accessToken: 'late'));
        await expectLater(pending, throwsStateError);
        notifier.setRefreshing(false);
        await dbWriteQueue.run(() {});
        expect(isar.trackPreferences.getSync(1), isNull);
        expect(container.read(provider), isNull);
      },
    );

    test('cleaning the database keeps what the local tracker holds', () {
      final kept = _manga('Kept')..favorite = false;
      final dropped = _manga('Dropped')..favorite = false;
      final inLibrary = _manga('Library')..favorite = true;
      final onlineOnly = _manga('Online')..favorite = false;
      isar.writeTxnSync(() {
        isar.mangas.putAllSync([kept, dropped, inLibrary, onlineOnly]);
        isar.tracks.putAllSync([
          newLocalTrack(kept, 0),
          Track(
            mangaId: onlineOnly.id,
            mediaId: 99,
            syncId: TrackerProviders.anilist.syncId,
            status: TrackStatus.reading,
          ),
        ]);
      });

      final names = mangaRepository.getNonFavorites().map((m) => m.name);
      expect(names, unorderedEquals(['Dropped', 'Online']));
    });

    test('entries are read by tracker and kind', () {
      final manga = _manga('M')..favorite = true;
      final anime = _manga('A')
        ..favorite = true
        ..itemType = ItemType.anime;
      isar.writeTxnSync(() {
        isar.mangas.putAllSync([manga, anime]);
        isar.tracks.putAllSync([
          newLocalTrack(manga, 0),
          newLocalTrack(anime, 0),
        ]);
      });
      final local = TrackerProviders.local.syncId;
      expect(
        trackRepository
            .getBySyncIdAndItemType(local, ItemType.anime)
            .map((t) => t.title),
        ['A'],
      );
      expect(trackRepository.mangaIdsBySyncId(local), {manga.id, anime.id});
    });
  });
}
