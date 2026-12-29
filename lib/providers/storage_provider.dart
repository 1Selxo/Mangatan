// ignore_for_file: depend_on_referenced_packages
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/eval/model/source_preference.dart';
import 'package:mangayomi/models/category.dart';
import 'package:mangayomi/repositories/settings_repository.dart';
import 'package:mangayomi/utils/error_toast.dart';
import 'package:mangayomi/models/changed.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/custom_button.dart';
import 'package:mangayomi/models/download.dart';
import 'package:mangayomi/models/epub_book_progress.dart';
import 'package:mangayomi/models/update.dart';
import 'package:mangayomi/models/history.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/backup_password_fallback.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/models/sync_preference.dart';
import 'package:mangayomi/models/track.dart';
import 'package:mangayomi/models/track_preference.dart';
import 'package:mangayomi/models/tracker_library_cache.dart';
import 'package:mangayomi/services/perf/benchmark_data_root.dart';
import 'package:mangayomi/services/windows_extension_server.dart';
import 'package:mangayomi/utils/extensions/string_extensions.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:path/path.dart' as path;
import 'package:mangayomi/utils/platform_utils.dart';

@visibleForTesting
String? linuxDocumentsFallbackPath(Map<String, String> environment) {
  final home = environment['HOME']?.trim();
  return home == null || home.isEmpty ? null : home;
}

/// Every collection of the app database, in the order it is opened with.
/// Tests open the same list so they never drift from the real layout.
const appIsarSchemas = <CollectionSchema<dynamic>>[
  MangaSchema,
  ChangedPartSchema,
  ChapterSchema,
  CategorySchema,
  CustomButtonSchema,
  UpdateSchema,
  HistorySchema,
  DownloadSchema,
  EpubBookProgressSchema,
  SourceSchema,
  SettingsSchema,
  TrackPreferenceSchema,
  TrackSchema,
  SyncPreferenceSchema,
  SourcePreferenceSchema,
  SourcePreferenceStringValueSchema,
  BackupPasswordFallbackSchema,
  TrackerLibraryCacheSchema,
];

class StorageProvider {
  static const _defaultDirectoryName = 'Mangatan';
  static const _legacyDirectoryName = 'Mangayomi';

  static final StorageProvider _instance = StorageProvider._internal();
  StorageProvider._internal() {
    // Compiles to nothing outside a benchmark harness build.
    applyBenchmarkDataRoot();
  }
  factory StorageProvider() => _instance;

  /// `path_provider_linux` asks `xdg-user-dir` for Documents. Minimal window
  /// manager installations often do not ship that executable, which used to
  /// make database initialization fail before the first frame. Preserve the
  /// traditional `~/Mangatan` location when HOME is available.
  Future<Directory> getDocumentsDirectory() async {
    try {
      return await getApplicationDocumentsDirectory();
    } catch (_) {
      if (!Platform.isLinux) rethrow;
      final home = linuxDocumentsFallbackPath(Platform.environment);
      if (home == null) rethrow;
      return Directory(home);
    }
  }

  Future<bool> requestPermission() async {
    if (!Platform.isAndroid) return true;
    return askPermission(Permission.manageExternalStorage);
  }

  Future<void> deleteBtDirectory() async {
    final btDir = Directory(await _btDirectoryPath());
    if (await btDir.exists()) await btDir.delete(recursive: true);
  }

  Future<void> deleteTmpDirectory() async {
    final tmpDir = Directory(await _tempDirectoryPath());
    if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
  }

  Future<Directory?> getDefaultDirectory() async {
    Directory? directory;
    if (Platform.isAndroid) {
      directory = Directory("/storage/emulated/0/Mangayomi/");
    } else {
      final dir = await getDocumentsDirectory();
      // The iOS documents directory is already app-specific, so appending an
      // additional branded directory would create unnecessary nesting.
      if (Platform.isIOS) return dir;
      directory = await _resolveDesktopAppDirectory(dir.path);
    }
    return directory;
  }

  /// mpv can play with its defaults even if Documents is redirected,
  /// unavailable or the user declined access to shared storage.
  Future<Directory?> getMpvDirectory({
    bool allowPermissionPrompt = true,
  }) async {
    try {
      final root = await getDefaultDirectory();
      if (root == null) return null;
      final dir = Directory(path.join(root.path, 'mpv'));
      if (allowPermissionPrompt) {
        await createDirectorySafely(dir.path);
      } else {
        await dir.create(recursive: true);
      }
      return await dir.exists() ? dir : null;
    } on Exception catch (error) {
      if (kDebugMode) {
        debugPrint('Optional mpv configuration unavailable: $error');
      }
      return null;
    }
  }

  Future<Directory> getExtensionServerDirectory({
    String installedJar = '',
  }) async {
    final local = Platform.isWindows && !kBenchmarkHarness
        ? windowsLocalRuntimeRoot(Platform.environment['LOCALAPPDATA'])
        : null;
    // A machine can have both roots after restoring a profile. Follow the
    // active installation and never probe a redirected Documents folder for
    // updates to an existing local runtime.
    if (local != null && path.isWithin(local, installedJar)) {
      return Directory(local).create(recursive: true);
    }
    final defaultDirectory = await getDefaultDirectory();
    if (defaultDirectory == null) {
      throw StateError('The app storage directory is unavailable');
    }
    final legacy = Directory(
      path.join(defaultDirectory.path, 'extension_server'),
    );
    if (local != null && !path.isWithin(legacy.path, installedJar)) {
      try {
        final directory = Directory(local);
        if (await directory.exists() ||
            !await legacy.exists() ||
            await legacy.list(followLinks: false).isEmpty) {
          return await directory.create(recursive: true);
        }
      } on FileSystemException {
        // A restricted profile can still use the original app directory.
      }
    }
    return legacy.create(recursive: true);
  }

  Future<Directory?> getBtDirectory() async {
    final dbDir = await _btDirectoryPath();
    await createDirectorySafely(dbDir);
    return Directory(dbDir);
  }

  Future<String> _btDirectoryPath() async {
    final defaultDirectory = await getDefaultDirectory();
    return path.join(defaultDirectory!.path, 'torrents');
  }

  Future<Directory?> getTmpDirectory() async {
    final tmpPath = await _tempDirectoryPath();
    await createDirectorySafely(tmpPath);
    return Directory(tmpPath);
  }

  Future<Directory> getCacheDirectory(String? imageCacheFolderName) async {
    final cacheImagesDirectory = path.join(
      (await getApplicationCacheDirectory()).path,
      imageCacheFolderName ?? 'cacheimagecover',
    );
    return Directory(cacheImagesDirectory);
  }

  Future<Directory> createCacheDirectory(String? imageCacheFolderName) async {
    final cachePath = await getCacheDirectory(imageCacheFolderName);
    await createDirectorySafely(cachePath.path);
    return cachePath;
  }

  Future<String> _tempDirectoryPath() async {
    final defaultDirectory = await getDirectory();
    return path.join(defaultDirectory!.path, 'tmp');
  }

  Future<Directory?> getIosBackupDirectory() async {
    final defaultDirectory = await getDefaultDirectory();
    String dbDir = path.join(defaultDirectory!.path, 'backup');
    await createDirectorySafely(dbDir);
    return Directory(dbDir);
  }

  Future<Directory?> getDirectory({Settings? settings}) async {
    Directory? directory;
    String dPath = "";
    try {
      final setting = settings ?? settingsRepository.currentOrNull;
      dPath = setting?.downloadLocation ?? "";
    } catch (e) {
      if (kDebugMode) {
        debugPrint("Could not get downloadLocation from Isar settings: $e");
      }
    }
    if (Platform.isAndroid) {
      directory = Directory(
        dPath.isEmpty ? "/storage/emulated/0/Mangayomi/" : "$dPath/",
      );
    } else {
      final dir = await getDocumentsDirectory();
      final p = dPath.isEmpty ? dir.path : dPath;
      // The iOS documents directory is already app-specific, so appending an
      // additional branded directory would create unnecessary nesting.
      if (Platform.isIOS) return Directory(p);
      directory = await _resolveDesktopAppDirectory(p);
    }
    return directory;
  }

  Future<Directory?> getMangaMainDirectory(
    Chapter chapter, {
    Settings? settings,
  }) async {
    final manga = chapter.manga.value!;
    final itemType = chapter.manga.value!.itemType;
    final itemTypePath = itemType == ItemType.manga
        ? "Manga"
        : itemType == ItemType.anime
        ? "Anime"
        : "Novel";
    final dir = await getDirectory(settings: settings);
    return Directory(
      path.join(
        dir!.path,
        'downloads',
        itemTypePath,
        '${manga.source} (${manga.lang!.toUpperCase()})',
        manga.name!.replaceForbiddenCharacters('_'),
      ),
    );
  }

  Future<Directory?> getMangaChapterDirectory(
    Chapter chapter, {
    Directory? mangaMainDirectory,
  }) async {
    final basedir = mangaMainDirectory ?? await getMangaMainDirectory(chapter);
    String scanlator = chapter.scanlator?.isNotEmpty ?? false
        ? "${chapter.scanlator!.replaceForbiddenCharacters('_')}_"
        : "";
    return Directory(
      path.join(
        basedir!.path,
        scanlator + chapter.name!.replaceForbiddenCharacters('_').trim(),
      ),
    );
  }

  Future<Directory?> getDatabaseDirectory() async {
    // On macOS, host the libmdbx / Isar database under Application Support
    // (app-private, not TCC-gated) instead of Documents. macOS denies
    // unsigned/sideloaded/dev builds access to ~/Documents when iCloud
    // "Desktop & Documents Folders" sync is enabled, surfacing as
    // `IsarError: Cannot open Environment: MdbxError (13): Permission denied`
    // and a black screen on launch. iOS keeps Documents so the DB remains
    // visible alongside backups via the Files app. Windows / Linux are
    // untouched — Documents is the conventional location there.
    final dir = Platform.isMacOS
        ? await getApplicationSupportDirectory()
        : await getDocumentsDirectory();
    String dbDir;
    if (Platform.isAndroid) return dir;
    if (Platform.isIOS) {
      // Put the database files inside /databases like on Windows, Linux
      // So they are not just in the app folders root dir
      dbDir = path.join(dir.path, 'databases');
    } else {
      final appDirectory = await _resolveDesktopAppDirectory(
        dir.path,
        existingChild: 'databases',
      );
      dbDir = path.join(appDirectory.path, 'databases');
    }
    if (Platform.isMacOS) {
      await _migrateLegacyMacosDatabase(dbDir);
    }
    await createDirectorySafely(dbDir);
    return Directory(dbDir);
  }

  /// One-shot migration: if a pre-existing macOS user has their database
  /// under the legacy Documents path and the new Application Support path
  /// is empty, rename it across so library / history / progress are not
  /// silently reset. Subsequent launches skip this branch because the new
  /// path already exists.
  Future<void> _migrateLegacyMacosDatabase(String newDbDir) async {
    try {
      final docs = await getApplicationDocumentsDirectory();
      final legacyDir = Directory(
        path.join(docs.path, 'Mangayomi', 'databases'),
      );
      if (!await legacyDir.exists()) return;
      final newDir = Directory(newDbDir);
      if (await newDir.exists()) {
        // Only migrate when the new location is empty — never overwrite.
        final entries = await newDir.list(followLinks: false).take(1).toList();
        if (entries.isNotEmpty) return;
      }
      await Directory(path.dirname(newDbDir)).create(recursive: true);
      await legacyDir.rename(newDbDir);
      if (kDebugMode) {
        debugPrint(
          '[storage] Migrated macOS DB from ${legacyDir.path} to $newDbDir',
        );
      }
    } catch (e) {
      // Migration is best-effort. Falling back to a fresh DB is preferable
      // to crashing on launch; the legacy database can still be moved
      // manually if needed.
      if (kDebugMode) {
        debugPrint('[storage] macOS DB migration skipped: $e');
      }
    }
  }

  /// User-imported reader fonts. Lives beside the database so the copies
  /// stay in app-owned storage (no all-files permission on Android) and are
  /// independent of wherever the user originally picked the file from.
  Future<Directory> getFontsDirectory() async {
    final dbDir = await getDatabaseDirectory();
    if (dbDir == null) {
      throw StateError('The app storage directory is unavailable');
    }
    final fontsDir = Platform.isAndroid
        ? path.join(dbDir.path, 'fonts')
        : path.join(path.dirname(dbDir.path), 'fonts');
    await Directory(fontsDir).create(recursive: true);
    return Directory(fontsDir);
  }

  Future<Directory?> getGalleryDirectory() async {
    String gPath;
    if (Platform.isAndroid) {
      gPath = "/storage/emulated/0/Pictures/Mangayomi/";
    } else {
      gPath = path.join((await getDirectory())!.path, 'Pictures');
    }
    await createDirectorySafely(gPath);
    return Directory(gPath);
  }

  /// Uses the new branded directory for fresh installs while continuing to
  /// open an existing legacy directory in place. This keeps user data intact
  /// without merging or renaming folders behind the user's back.
  Future<Directory> _resolveDesktopAppDirectory(
    String parentPath, {
    String? existingChild,
  }) async {
    final current = Directory(path.join(parentPath, _defaultDirectoryName));
    final legacy = Directory(path.join(parentPath, _legacyDirectoryName));

    if (existingChild != null) {
      if (await Directory(path.join(current.path, existingChild)).exists()) {
        return current;
      }
      if (await Directory(path.join(legacy.path, existingChild)).exists()) {
        return legacy;
      }
    }

    if (await current.exists()) return current;
    if (await legacy.exists()) return legacy;

    return current;
  }

  Future<void> createDirectorySafely(String dirPath) async {
    final dir = Directory(dirPath);
    try {
      await dir.create(recursive: true);
    } catch (_) {
      if (await requestPermission()) {
        try {
          await dir.create(recursive: true);
        } catch (e) {
          if (kDebugMode) {
            debugPrint('Initial directory creation failed for $dirPath: $e');
          }
        }
      } else {
        if (kDebugMode) {
          debugPrint('Permission denied. Cannot create: $dirPath');
        }
      }
    }
  }

  /// Each worker needs its own Isar handle. Only [initDB] on the main
  /// isolate runs launch migrations and marks trackers for refresh.
  Future<Isar> openDatabase(String directory, {bool inspector = false}) =>
      Isar.open(
        appIsarSchemas,
        directory: directory,
        name: "mangayomiDb",
        inspector: inspector,
      );

  Future<Isar> initDB(String? path, {bool inspector = false}) async {
    final dir = path == null
        ? (await getDatabaseDirectory())!
        : Directory(path);
    final isar = await openDatabase(dir.path, inspector: inspector);

    Future<void> seedSettingsIfMissing() async {
      // A full settings row can include thousands of chapter page indexes.
      if (await isar.settings.where().idEqualTo(227).isEmpty()) {
        // Only the initial row defaults to dark on TV, so later edits stick.
        await isar.writeTxn(
          () async => isar.settings.put(Settings()..themeIsDark = isTv),
        );
      }
    }

    try {
      await seedSettingsIfMissing();
    } catch (_) {
      if (await requestPermission()) {
        try {
          await seedSettingsIfMissing();
        } catch (e) {
          if (kDebugMode) {
            debugPrint("Failed after retry with permission: $e");
          }
        }
      } else {
        if (kDebugMode) {
          debugPrint("Permission denied during Database init fallback.");
        }
      }
    }

    await _migrateDesktopReaderToWindowed(isar, dir);
    await _migrateLegacyCoverPageMode(isar);

    final prefs = await isar.trackPreferences
        .filter()
        .syncIdIsNotNull()
        .findAll();
    if (prefs.isNotEmpty) {
      await isar.writeTxn(
        () => isar.trackPreferences.putAll([
          for (final pref in prefs) pref..refreshing = true,
        ]),
      );
    }

    if (await isar.customButtons.where().isEmpty()) {
      await isar.writeTxn(
        () => isar.customButtons.put(
          CustomButton(
            title: "+85 s",
            codePress: """local intro_length = mp.get_property_native("user-data/current-anime/intro-length")
aniyomi.right_seek_by(intro_length)""",
            codeLongPress: """aniyomi.int_picker("Change intro length", "%ds", 0, 255, 1, "user-data/current-anime/intro-length")""",
            codeStartup: """function update_button(_, length)
  if length ~= nil then
    if length == 0 then
	  aniyomi.hide_button()
	  return
	else
	  aniyomi.show_button()
	end
    aniyomi.set_button_title("+" .. length .. " s")
  end
end

if \$isPrimary then
  mp.observe_property("user-data/current-anime/intro-length", "number", update_button)
end""",
            isFavourite: true,
            pos: 0,
          ),
        ),
      );
    }

    return isar;
  }

  Future<void> _migrateDesktopReaderToWindowed(
    Isar isar,
    Directory databaseDirectory,
  ) async {
    if (!(Platform.isWindows || Platform.isLinux || Platform.isMacOS)) return;
    final marker = File(
      path.join(databaseDirectory.path, '.windowed-reader-default-v1'),
    );
    if (await marker.exists()) return;
    try {
      final settings = await isar.settings
          .where()
          .idEqualTo(227)
          .filter()
          .fullScreenReaderEqualTo(true)
          .findFirst();
      if (settings != null) {
        await isar.writeTxn(() async {
          await isar.settings.put(settings..fullScreenReader = false);
        });
      }
      await marker.writeAsString('done', flush: true);
    } catch (error) {
      if (kDebugMode) {
        debugPrint('[storage] Windowed reader migration skipped: $error');
      }
    }
  }

  /// Older Mangatan had a "double page with cover offset" default page mode.
  /// The reader now follows upstream: double page, with "Single first page"
  /// showing the first page alone. Done once; updatedAt is left alone, as
  /// this only restates the same choice.
  Future<void> _migrateLegacyCoverPageMode(Isar isar) async {
    try {
      final settings = await isar.settings
          .where()
          .idEqualTo(227)
          .filter()
          .defaultPageModeEqualTo(PageMode.legacyDoublePageCover)
          .findFirst();
      if (settings == null) return;
      await isar.writeTxn(() async {
        await isar.settings.put(
          settings
            ..defaultPageMode = PageMode.doublePage
            ..doublePageSingleFirstPage = true,
        );
      });
    } catch (error) {
      if (kDebugMode) {
        debugPrint('[storage] Cover page mode migration skipped: $error');
      }
    }
  }
}

/// Whether [permission] is granted, asking for it when it is not.
///
/// A device without the screen that grants it throws when asked: Google TV
/// has none for all files access, and opening an episode crashed there
/// (#1069). That is recorded and answers no, as a refusal does.
Future<bool> askPermission(Permission permission) async {
  try {
    if (await permission.isGranted) return true;
    return (await permission.request()).isGranted;
  } catch (e, stack) {
    recordError(e, stack: stack, source: 'permission ${permission.toString()}');
    return false;
  }
}
