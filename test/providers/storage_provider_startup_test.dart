import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/models/custom_button.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/track_preference.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/utils/platform_utils.dart';

import '../test_utils/isar_library.dart';

Future<(bool?, int)> _readFromWorker(String directory, String library) =>
    Isolate.run(() async {
      await Isar.initializeIsarCore(libraries: {Abi.current(): library});
      final db = await StorageProvider().openDatabase(directory);
      try {
        return (
          db.trackPreferences.getSync(6)?.refreshing,
          db.customButtons.countSync(),
        );
      } finally {
        await db.close();
      }
    });

void main() {
  late String library;
  late Directory directory;
  final storage = StorageProvider();

  setUpAll(() async {
    library = await isarTestLibraryPath();
    await Isar.initializeIsarCore(libraries: {Abi.current(): library});
  });

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('startup-db-');
    addTearDown(() => directory.delete(recursive: true));
  });

  test('a fresh launch seeds defaults once and preserves edits', () async {
    debugIsTvOverride = true;
    addTearDown(() => debugIsTvOverride = null);
    final fresh = await storage.initDB(directory.path);
    try {
      final settings = fresh.settings.getSync(227)!;
      expect(settings.themeIsDark, isTrue);
      final button = fresh.customButtons.where().findAllSync().single;
      fresh.writeTxnSync(() {
        fresh.settings.putSync(settings..themeIsDark = false);
        fresh.customButtons.putSync(button..title = 'Edited');
      });
    } finally {
      await fresh.close();
    }

    final next = await storage.initDB(directory.path);
    addTearDown(() => next.close());
    expect(next.settings.getSync(227)!.themeIsDark, isFalse);
    expect(next.customButtons.where().findAllSync().single.title, 'Edited');
  });

  test('only the main launch migrates settings and resets trackers', () async {
    final old = await storage.openDatabase(directory.path);
    try {
      old.writeTxnSync(() {
        old.settings.putSync(
          Settings(
            defaultPageMode: PageMode.legacyDoublePageCover,
            fullScreenReader: true,
            chapterPageIndexList: [ChapterPageIndex(chapterId: 7, index: 41)],
          ),
        );
        old.trackPreferences.putSync(
          TrackPreference(syncId: 6, refreshing: false),
        );
      });
    } finally {
      await old.close();
    }

    final app = await storage.initDB(directory.path);
    addTearDown(() => app.close());
    final settings = app.settings.getSync(227)!;
    expect(settings.defaultPageMode, PageMode.doublePage);
    expect(settings.doublePageSingleFirstPage, isTrue);
    expect(settings.fullScreenReader, !isDesktop);
    expect(settings.chapterPageIndexList!.single.index, 41);
    final tracker = app.trackPreferences.getSync(6)!;
    expect(tracker.refreshing, isTrue);

    // A late worker must see edits, including a completed tracker refresh.
    app.writeTxnSync(() {
      app.trackPreferences.putSync(tracker..refreshing = false);
      app.customButtons.clearSync();
    });
    expect(await _readFromWorker(app.directory!, library), (false, 0));
    expect(app.trackPreferences.getSync(6)!.refreshing, isFalse);
    expect(app.customButtons.countSync(), 0);
  });
}
