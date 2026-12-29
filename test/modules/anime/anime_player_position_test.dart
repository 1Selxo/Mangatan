import 'dart:ffi';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/main.dart' as app;
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/history.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/models/track.dart';
import 'package:mangayomi/modules/anime/providers/anime_player_controller_provider.dart';
import 'package:mangayomi/repositories/settings_repository.dart';
import 'package:mangayomi/services/external_video.dart';
import 'package:mangayomi/services/get_video_list.dart';
import 'package:path/path.dart' as p;

import '../../test_utils/isar_library.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory databaseDirectory;
  late Isar database;
  late ProviderContainer container;

  setUpAll(() async {
    await Isar.initializeIsarCore(
      libraries: {Abi.current(): await isarTestLibraryPath()},
    );
  });

  setUp(() async {
    databaseDirectory = await Directory.systemTemp.createTemp(
      'mangatan-anime-position-',
    );
    database = await Isar.open(
      [
        MangaSchema,
        ChapterSchema,
        HistorySchema,
        SettingsSchema,
        SourceSchema,
        TrackSchema,
      ],
      directory: databaseDirectory.path,
      name: 'anime_position_test',
    );
    app.isar = database;
    await database.writeTxn(() => database.settings.put(Settings()));
    container = ProviderContainer(retry: (_, _) => null);
  });

  tearDown(() async {
    container.dispose();
    await database.close(deleteFromDisk: true);
    if (await databaseDirectory.exists()) {
      await databaseDirectory.delete(recursive: true);
    }
  });

  test(
    'opening a video directly plays the source without importing it',
    () async {
      final path = p.join(databaseDirectory.path, 'レコーディング #1 100%.mp4');
      final file = File(path)..createSync();
      final platform = Platform.isWindows
          ? TargetPlatform.windows
          : TargetPlatform.linux;
      final uri = app.initialDesktopAppLinkFromArguments([
        file.absolute.path,
      ], platform: platform);
      final video = (await ExternalVideo.open(uri!, platform: platform))!;
      final episode = video.createEpisode();
      final streams = await container.read(
        getVideoListProvider(episode: episode).future,
      );
      expect(streams.$1.single.url, file.absolute.path);
      expect(streams.$2, isTrue);
      final controller = container.read(
        animeStreamControllerProvider(episode: episode).notifier,
      );
      expect(controller.getCurrentPosition(), Duration.zero);
      expect(controller.hasNextEpisode, isFalse);
      expect(controller.hasPreviousEpisode, isFalse);
      await controller.setCurrentPosition(
        const Duration(seconds: 5),
        const Duration(seconds: 10),
        save: true,
      );
      await controller.completeEpisode(const Duration(seconds: 10));
      expect(database.mangas.countSync(), 0);
      expect(database.chapters.countSync(), 0);
      expect(database.historys.countSync(), 0);
      await video.close();
      expect(file.existsSync(), isTrue);
    },
  );

  test('a queued sync write waits for an in-flight progress save', () async {
    final episode = Chapter(mangaId: 1, name: 'Episode 1', isRead: false);
    await database.writeTxn(() => database.chapters.put(episode));

    // Isar rejects a synchronous transaction while an async one is open. Both
    // writes go through the write queue, so the settings write waits.
    final progress = container
        .read(animeStreamControllerProvider(episode: episode).notifier)
        .setCurrentPosition(
          const Duration(seconds: 30),
          const Duration(minutes: 24),
          save: true,
        );
    final settings = settingsRepository.update((s) => s.cropBorders = true);
    await Future.wait([progress, settings]);

    expect((await database.chapters.get(episode.id!))?.lastPageRead, '30000');
    expect((await database.settings.get(227))?.cropBorders, isTrue);
  });

  test('saving anime progress persists its total duration for sync', () async {
    final episode = Chapter(mangaId: 1, name: 'Episode 1', isRead: false);
    await database.writeTxn(() => database.chapters.put(episode));

    await container
        .read(animeStreamControllerProvider(episode: episode).notifier)
        .setCurrentPosition(
          const Duration(seconds: 49),
          const Duration(minutes: 24),
          save: true,
        );

    final saved = await database.chapters.get(episode.id!);
    expect(saved?.lastPageRead, '49000');
    expect(saved?.duration, '1440000');
  });

  test('a late progress save cannot reinsert a removed episode', () async {
    final episode = Chapter(mangaId: 1, name: 'Episode 1');
    await database.writeTxn(() => database.chapters.put(episode));
    final controller = container.read(
      animeStreamControllerProvider(episode: episode).notifier,
    );
    await database.writeTxn(() => database.chapters.delete(episode.id!));
    await controller.setCurrentPosition(
      const Duration(seconds: 10),
      const Duration(seconds: 60),
      save: true,
    );
    expect(await database.chapters.count(), 0);
  });

  test('a queued position update preserves a concurrent bookmark', () async {
    final episode = Chapter(
      mangaId: 1,
      name: 'Episode 1',
      isRead: null,
      lastPageRead: 'corrupt',
    );
    await database.writeTxn(() => database.chapters.put(episode));
    final controller = container.read(
      animeStreamControllerProvider(episode: episode).notifier,
    );
    expect(controller.getCurrentPosition(), Duration.zero);
    await database.writeTxn(() async {
      final stored = (await database.chapters.get(episode.id!))!;
      await database.chapters.put(stored..isBookmarked = true);
    });
    await controller.setCurrentPosition(
      const Duration(seconds: 10),
      const Duration(seconds: 60),
      save: true,
    );
    final stored = (await database.chapters.get(episode.id!))!;
    expect(stored.isBookmarked, isTrue);
    expect(stored.lastPageRead, '10000');
    expect(controller.getCurrentPosition(), const Duration(seconds: 10));
  });

  test(
    'an exit save cannot undo a queued completion without a duration',
    () async {
      final episode = Chapter(mangaId: 1, name: 'Episode 1');
      await database.writeTxn(() => database.chapters.put(episode));
      final controller = container.read(
        animeStreamControllerProvider(episode: episode).notifier,
      );
      await Future.wait([
        controller.completeEpisode(
          Duration.zero,
          lastPosition: const Duration(seconds: 42),
        ),
        controller.setCurrentPosition(Duration.zero, Duration.zero, save: true),
      ]);
      final stored = (await database.chapters.get(episode.id!))!;
      expect(stored.isRead, isTrue);
      expect(stored.lastPageRead, '42000');
      expect(controller.getCurrentPosition(), Duration.zero);
    },
  );

  test(
    'completing playback marks the episode seen and updates history',
    () async {
      final manga = Manga(
        source: 'Source',
        author: '',
        artist: '',
        genre: const [],
        imageUrl: null,
        lang: 'en',
        link: '/anime',
        name: 'Anime',
        status: Status.ongoing,
        description: '',
        sourceId: 1,
      );
      await database.writeTxn(() => database.mangas.put(manga));
      final episode = Chapter(
        mangaId: manga.id,
        name: 'Episode 1',
        isRead: false,
      )..manga.value = manga;
      await database.writeTxn(() async {
        await database.chapters.put(episode);
        await episode.manga.save();
      });

      await container
          .read(animeStreamControllerProvider(episode: episode).notifier)
          .completeEpisode(const Duration(minutes: 24), elapsedSeconds: 42);

      final saved = await database.chapters.get(episode.id!);
      final history = await database.historys.where().findFirst();
      expect(saved?.isRead, isTrue);
      expect(saved?.lastPageRead, '1440000');
      expect(saved?.duration, '1440000');
      expect(history?.mangaId, manga.id);
      expect(history?.chapterId, episode.id);
      expect(history?.readingTimeSeconds, 42);
    },
  );
}
