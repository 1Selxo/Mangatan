import 'dart:io'; // For I/O-operations

import 'package:isar_community/isar.dart'; // Isar database package for local storage
import 'package:mangayomi/main.dart'; // Exposes the global `isar` instance
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/epub_book_progress.dart';
import 'package:mangayomi/modules/library/providers/local_archive.dart';
import 'package:mangayomi/src/rust/api/epub.dart';
import 'package:mangayomi/services/epub_chapter_metadata.dart';
import 'package:mangayomi/services/sync/chimahon_novel_materializer.dart';
import 'package:mangayomi/utils/extensions/others.dart';
import 'package:path/path.dart' as p; // For manipulating file system paths
import 'package:bot_toast/bot_toast.dart'; // For Exceptions
import 'package:mangayomi/models/manga.dart'; // Has Manga model and ItemType enum
import 'package:mangayomi/models/chapter.dart'; // Has Chapter model with archivePath
import 'package:flutter/foundation.dart';
import 'package:mangayomi/repositories/settings_repository.dart';
import 'package:mangayomi/repositories/db_write_queue.dart';
import 'package:mangayomi/eval/model/m_bridge.dart' show botToast;
import 'package:mangayomi/modules/library/providers/local_details.dart';
import 'package:mangayomi/services/local_folders.dart';
import 'package:mangayomi/utils/localized_message.dart';
import 'package:shiori/shiori.dart' show ShioriToastTone;
import 'package:riverpod_annotation/riverpod_annotation.dart'; // Annotations for code generation
part 'file_scanner.g.dart';

/// Folder scanning can safely infer one cloud placeholder only when there is
/// exactly one EPUB. Multi-book folders retain their normal grouped-library
/// behavior and leave every cloud placeholder for explicit reconciliation.
bool canAutoLinkScannedCloudNovel(int epubFileCount) => epubFileCount == 1;

/// Prevents a scanned EPUB from moving an empty progress row out of a second
/// cloud parent. Only progress already owned by the selected folder parent is
/// eligible for in-place adoption.
List<EpubBookProgress> scannedNovelProgressCandidates(
  Iterable<EpubBookProgress> progresses,
  int parentId,
) => progresses
    .where((progress) => progress.mangaId == parentId)
    .toList(growable: false);

final _windowsDrive = RegExp(r'^[a-zA-Z]:[\\/]');

bool _isWindowsPath(String path) =>
    _windowsDrive.hasMatch(path) || path.startsWith(r'\\');

/// Produces a stable identity for a local filesystem path.
///
/// Windows paths are case-insensitive and may arrive with either separator.
/// Keeping the drive/root in the key is important: a custom folder on `D:`
/// must never alias a title with the same relative path on `C:`.
String localLibraryPathKey(String path) {
  final windows = _isWindowsPath(path);
  final normalized = (windows ? p.windows : p.posix).normalize(path);
  return windows ? normalized.toLowerCase() : normalized;
}

/// A scanned title's link is its absolute directory, one level below the
/// selected library. Two drives can contain a shelf with the same name.
bool localTitleInFolder(String? link, String folder) {
  if (link == null || link.isEmpty || folder.isEmpty) return false;
  final paths = _isWindowsPath(folder) ? p.windows : p.posix;
  final title = localLibraryPathKey(link);
  return title != paths.dirname(title) &&
      paths.dirname(title) == localLibraryPathKey(folder);
}

@riverpod
class LocalFoldersState extends _$LocalFoldersState {
  @override
  List<String> build() {
    return isar.settings.getSync(227)!.localFolders ?? [];
  }

  void set(List<String> value) {
    state = value;
    settingsRepository.update((settings) => settings.localFolders = value);
  }
}

/// Scans `Mangatan/local` folder (if exists) for Mangas/Animes and imports in library.
///
/// **Folder structure:**
/// ```
/// Mangatan/local/MangaName/CustomCover.jpg (optional)
/// Mangatan/local/MangaName/Chapter1/Page1.jpg
/// Mangatan/local/MangaName/Chapter2.cbz (or .cbr/.rar)
/// Mangatan/local/AnimeName/Episode1.mp4
/// Mangatan/local/NovelName/NovelName.epub
/// ```
/// **Supported filetypes:** (taken from lib/modules/library/providers/local_archive.dart, line 98)
/// ```
/// Videotypes:   mp4, mov, avi, flv, wmv, mpeg, mkv
/// Imagetypes:   jpg, jpeg, png, webp, avif
/// Archivetypes: cbz, zip, cbr, rar, cbt, tar
/// Other types: epub
/// ```
@riverpod
Future<void> scanLocalLibrary(Ref ref) async {
  // Callers often await/ignore .future without listening, which would dispose
  // this auto-dispose provider mid-scan and break every ref use below.
  final keepAlive = ref.keepAlive();
  try {
    // Get /local directory
    final localDir = await getLocalLibrary();
    final customDirs = ref.read(localFoldersStateProvider);
    final roots = <String>{if (localDir != null) localDir.path, ...customDirs};
    final seen = <String>{};
    for (final root in roots) {
      if (!seen.add(localLibraryPathKey(root))) continue;
      try {
        await scanLocalDirectory(Directory(root));
      } on FileSystemException catch (error) {
        // A disconnected drive should not suppress later libraries.
        debugPrint('Cannot scan local library: ${error.message}');
      }
    }
  } finally {
    keepAlive.close();
  }
}

final _activeScans = <String, Future<void>>{};

/// Startup, a folder picker and a manual refresh can discover the same shelf
/// before the first scan has assigned IDs. Share that work until it finishes.
Future<void> scanLocalDirectory(Directory dir) {
  final key = localLibraryPathKey(dir.absolute.path);
  return _activeScans.putIfAbsent(
    key,
    () => _scanDirectory(dir).whenComplete(() {
      _activeScans.remove(key);
    }),
  );
}

Future<bool> _containsPage(Directory dir) async {
  final name = p.basename(dir.path);
  if (name.startsWith('.') || name.toLowerCase().endsWith('_subtitles')) {
    return false;
  }
  try {
    return await dir.list().any((e) => e is File && _isImage(e.path));
  } on FileSystemException {
    return false;
  }
}

Future<void> _scanDirectory(Directory dir) async {
  if (!await dir.exists()) return;

  final dateNow = DateTime.now().millisecondsSinceEpoch;

  // Fetch all existing mangas in library that are in /local (or \local)
  final List<Manga> existingMangas = await isar.mangas
      .filter()
      .sourceEqualTo("local")
      .or()
      .linkContains("Mangatan/local")
      .or()
      .linkContains("Mangatan\\local")
      .or()
      .linkContains("Mangayomi/local")
      .or()
      .linkContains("Mangayomi\\local")
      .findAll();
  // A restored or hand-edited row can lack its path; it cannot be matched to
  // a folder, and must not abort the whole scan.
  final mangaMap = {
    for (final manga in existingMangas)
      if (localTitleInFolder(manga.link, dir.path))
        localLibraryPathKey(manga.link!): manga,
  };

  // A path projection avoids decoding chapter text, subtitles and progress for
  // every chapter in every configured library on each startup.
  final ids = mangaMap.values.map((m) => m.id).nonNulls.toList();
  final existingPaths = <String>{};
  if (ids.isNotEmpty) {
    final paths = await isar.chapters
        .where()
        .anyOf(ids, (q, id) => q.mangaIdEqualToAnyIsRead(id))
        .archivePathProperty()
        .findAll();
    existingPaths.addAll(paths.nonNulls.map(localLibraryPathKey));
  }
  final mangaByFolder = <String, Manga>{};
  final changedMangas = <Manga>{};
  final newChapters = <({String path, bool imageFolder})>[];
  List<EpubBookProgress>? cloudProgress;
  const materializer = ChimahonNovelMaterializer();
  // A matching cloud placeholder must keep its exact source/link markers
  // until every EPUB in the folder has passed the full parser. Otherwise a
  // malformed file could turn remote cache into apparent local sync intent.
  final pendingCloudFolderByParentId = <int, String>{};

  void addNewChapters(Iterable<FileSystemEntity> items, bool imageFolder) {
    for (final chapter in items) {
      if (existingPaths.add(localLibraryPathKey(chapter.path))) {
        newChapters.add((path: chapter.path, imageFolder: imageFolder));
      }
    }
  }

  // Iterate over each sub-directory (each representing a title, Manga or Anime)
  await for (final folder in dir.list()) {
    if (folder is! Directory) continue;
    final title = p.basename(folder.path); // Anime/Manga title
    final folderPathKey = localLibraryPathKey(folder.path);

    // List all folders and files inside a Manga/Anime title
    late final List<FileSystemEntity> children;
    try {
      children = await folder.list().toList();
    } on FileSystemException {
      // Network shares and removable folders can disappear mid-scan.
      continue;
    }
    final subDirs = [
      for (final d in children.whereType<Directory>())
        if (await _containsPage(d)) d,
    ];
    final files = children.whereType<File>().toList();
    final hasImagesFolders = subDirs.isNotEmpty;
    final hasArchives = files.any((f) => _isArchive(f.path));
    final hasVideos = files.any((f) => _isVideo(f.path));
    final epubFiles = files.where((file) => _isEpub(file.path)).toList();
    final hasEpubs = epubFiles.isNotEmpty;
    late ItemType itemType;
    if (hasImagesFolders || hasArchives) {
      itemType = ItemType.manga;
    } else if (hasVideos) {
      itemType = ItemType.anime;
    } else if (hasEpubs) {
      itemType = ItemType.novel;
    } else {
      continue; // nothing to import from this folder
    }
    // Does Manga/Anime already exist in library?
    final existingManga = mangaMap.containsKey(folderPathKey);

    // Create new Manga entry if it doesn't already exist
    Manga manga;
    if (existingManga) {
      manga = mangaMap[folderPathKey]!;
    } else {
      Manga? matchingCloudParent;
      if (itemType == ItemType.novel &&
          canAutoLinkScannedCloudNovel(epubFiles.length)) {
        cloudProgress ??= (await isar.epubBookProgress.where().findAll())
            .where(materializer.isCloudOnlyProgress)
            .toList();
        // Most shelves have no cloud placeholders. Parse each book just once
        // in the content pass in that case.
        if (cloudProgress.isNotEmpty) {
          try {
            final book = await parseEpubFromPath(
              epubPath: epubFiles.single.path,
              fullData: false,
            );
            final progress = materializer.matchingCloudProgress(
              progresses: cloudProgress,
              title: book.name,
              author: book.author,
            );
            if (progress != null &&
                !pendingCloudFolderByParentId.containsKey(progress.mangaId)) {
              final parent = await isar.mangas.get(progress.mangaId);
              if (parent?.isLocalArchive == true &&
                  parent?.itemType == ItemType.novel) {
                matchingCloudParent = parent;
              }
            }
          } catch (_) {
            // Validation during the content pass below reports malformed EPUBs.
          }
        }
      }
      if (matchingCloudParent != null) {
        manga = matchingCloudParent;
        final parentId = manga.id;
        if (parentId != null) {
          pendingCloudFolderByParentId[parentId] = folder.path;
        }
      } else {
        manga = Manga(
          favorite: false,
          source: 'local',
          author: '',
          artist: '',
          genre: [],
          imageUrl: '',
          lang: '',
          link: folder.path,
          name: title,
          status: Status.unknown,
          description: '',
          isLocalArchive: true,
          itemType: itemType,
          dateAdded: dateNow,
          lastUpdate: dateNow,
          sourceId: null,
        );
      }
    }

    var metadataChanged = false;
    // Older scans blanked the name of a series whose metadata file had no
    // "name"; a nameless series is hidden from Browse → Local.
    if ((manga.name ?? '').trim().isEmpty) {
      manga.updateSourceTitle(title);
      metadataChanged = true;
    }

    // Detect a single image in item's root and use it as custom cover
    final imageFiles = files.where((f) => _isImage(f.path)).toList();
    if (imageFiles.length == 1) {
      try {
        final bytes = await imageFiles.single.readAsBytes();
        if (!listEquals(manga.customCoverImage, bytes)) {
          manga.customCoverImage = bytes.getCoverImage;
          metadataChanged = true;
        }
      } catch (e) {
        BotToast.showText(text: "Error reading cover image: $e");
      }
    }

    final jsonFiles = files.where((f) => _isJson(f.path)).toList()
      // Mihon's details.json first, when a folder has several.
      ..sort(
        (a, b) => (p.basename(b.path).toLowerCase() == 'details.json' ? 1 : 0)
            .compareTo(
              p.basename(a.path).toLowerCase() == 'details.json' ? 1 : 0,
            ),
      );
    if (jsonFiles.isNotEmpty) {
      final file = jsonFiles.first;
      try {
        final details = LocalDetails.parse(
          await File(file.path).readAsString(),
          fileName: p.basename(file.path),
        );
        // Only what the file says: a missing title keeps the folder name
        // (a series without a name is hidden from Browse → Local).
        if (details.title != null && manga.sourceTitle != details.title) {
          manga.updateSourceTitle(details.title);
          metadataChanged = true;
        }
        if (details.description != null &&
            manga.description != details.description) {
          manga.description = details.description;
          metadataChanged = true;
        }
        if (details.artist != null && manga.artist != details.artist) {
          manga.artist = details.artist;
          metadataChanged = true;
        }
        if (details.author != null && manga.author != details.author) {
          manga.author = details.author;
          metadataChanged = true;
        }
        if (details.genres != null &&
            !listEquals(manga.genre, details.genres)) {
          manga.genre = details.genres;
          metadataChanged = true;
        }
        if (details.status != null && manga.status != details.status) {
          manga.status = details.status!;
          metadataChanged = true;
        }
      } catch (e) {
        final reason = e is FormatException ? e.message : '$e';
        botToast(
          localizedMessage(
            (l10n) => l10n.local_metadata_invalid(
              p.basename(file.path),
              title,
              reason,
            ),
          ),
          tone: ShioriToastTone.error,
          second: 6,
        );
      }
    }

    if (metadataChanged && existingManga) {
      manga.lastUpdate = dateNow;
      changedMangas.add(manga);
    }
    mangaByFolder[folderPathKey] = manga;

    // Scan chapters/episodes
    if (hasImagesFolders) {
      // Each subdirectory is a chapter
      addNewChapters(subDirs, hasImagesFolders);
    } // Possible that image folders and archives are mixed in one manga
    if (hasArchives) {
      // Each comic archive file is a chapter
      final archives = files.where((f) => _isArchive(f.path)).toList();
      addNewChapters(archives, false);
    }
    if (hasVideos) {
      // Each .mp4 is an episode
      final videos = files.where((f) => _isVideo(f.path)).toList();
      addNewChapters(videos, false);
    }
    if (hasEpubs) {
      // Each .epub
      addNewChapters(epubFiles, false);
    }
  }

  // Keep I/O and parsing outside the transaction. Persist new titles only
  // after at least one chapter passed validation. No partial library should
  // be left behind if an EPUB fails to open or a drive disappears.
  final chaptersToSave = <Chapter>[];
  final epubProgressToSave = <EpubBookProgress, Manga>{};
  for (final chapter in newChapters) {
    final chapterPath = chapter.path;
    final manga = mangaByFolder[localLibraryPathKey(p.dirname(chapterPath))];
    if (manga != null) {
      if (manga.itemType == ItemType.novel) {
        late final EpubNovel book;
        try {
          book = await parseEpubFromPath(epubPath: chapterPath, fullData: true);
        } catch (error) {
          // A damaged book must not prevent all other chapters from being
          // committed or turn a cloud placeholder into a local file.
          botToast(
            localizedMessage(
              (l10n) => l10n.error_getting_local_library(
                '${p.basename(chapterPath)}: $error',
              ),
            ),
            tone: ShioriToastTone.error,
          );
          continue;
        }

        final pendingCloudFolder = pendingCloudFolderByParentId[manga.id];
        if (pendingCloudFolder != null) {
          manga
            ..source = 'local'
            ..link = pendingCloudFolder
            ..lastUpdate = dateNow
            ..description = manga.description == chimahonMissingEpubGuidance
                ? ''
                : manga.description;
        }

        if (book.cover != null) {
          manga.customCoverImage = book.cover!.getCoverImage;
        }
        chaptersToSave.addAll(
          epubShortcutChapters(
            book: book,
            manga: manga,
            mangaId: manga.id!,
            archivePath: chapterPath,
          ),
        );
        final progress = materializer.progressForImportedEpub(
          progresses: manga.id == Isar.autoIncrement
              ? const []
              : await isar.epubBookProgress
                    .where()
                    .mangaIdEqualToAnyArchivePath(manga.id!)
                    .findAll(),
          mangaId: manga.id!,
          archivePath: chapterPath,
          title: book.name,
          author: book.author,
          lang: book.language,
        );
        epubProgressToSave[progress] = manga;
      } else {
        final stat = await FileStat.stat(chapterPath);
        if (stat.type == FileSystemEntityType.notFound) continue;
        final chap = Chapter(
          mangaId: manga.id,
          name: chapter.imageFolder
              ? p.basename(chapterPath)
              : p.basenameWithoutExtension(chapterPath),
          dateUpload: dateNow.toString(),
          archivePath: chapterPath,
          downloadSize: stat.type == FileSystemEntityType.file
              ? stat.size.formattedFileSize()
              : null,
        );
        chap.manga.value = manga;
        chaptersToSave.add(chap);
      }
      if (manga.isLocalArchive != true) manga.hasLocalChapterOverlay = true;
      manga.lastUpdate = dateNow;
      changedMangas.add(manga);
    }
  }
  if (changedMangas.isEmpty) return;
  await dbWriteQueue.run(
    () => isar.writeTxn(() async {
      // Isar assigns IDs to the same parent objects. Both native links
      // and portable IDs must point at the generated rows.
      await isar.mangas.putAll(changedMangas.toList());
      if (chaptersToSave.isEmpty) return;
      for (final chapter in chaptersToSave) {
        chapter.mangaId = chapter.manga.value!.id;
      }
      await isar.chapters.putAll(chaptersToSave);
      if (epubProgressToSave.isNotEmpty) {
        epubProgressToSave.forEach((progress, parent) {
          progress.mangaId = parent.id!;
        });
        await isar.epubBookProgress.putAll(epubProgressToSave.keys.toList());
      }
      for (final chap in chaptersToSave) {
        await chap.manga.save();
      }
    }),
  );
}

/// Returns if file is a json
bool _isJson(String path) {
  final ext = p.extension(path).toLowerCase();
  return ext == '.json';
}

/// Returns if file is an image
bool _isImage(String path) {
  final ext = p.extension(path).toLowerCase();
  return ext == '.jpg' ||
      ext == '.jpeg' ||
      ext == '.png' ||
      ext == '.webp' ||
      ext == '.avif';
}

/// Returns if file is an archive
bool _isArchive(String path) {
  final ext = p.extension(path).toLowerCase();
  return ext == '.cbz' ||
      ext == '.zip' ||
      ext == '.cbr' ||
      ext == '.rar' ||
      ext == '.cbt' ||
      ext == '.tar';
}

/// Returns if file is a video
bool _isVideo(String path) {
  final ext = p.extension(path).toLowerCase();
  const videoExtensions = {
    '.mp4',
    '.mov',
    '.avi',
    '.flv',
    '.wmv',
    '.mpeg',
    '.mkv',
  };
  return videoExtensions.contains(ext);
}

/// Returns if file is an epub or html
bool _isEpub(String path) {
  final ext = p.extension(path).toLowerCase();
  return ext == '.epub';
}
