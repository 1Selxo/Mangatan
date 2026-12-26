part of 'chimahon_drive_packets.dart';

typedef _LocalBook = ({DriveNovelOp book, DriveNovelChapterOp? volume});

/// Mangatan has one resume position per imported EPUB. Chimahon addresses
/// local books by folder and gives each volume its own chapter URL.
class _DriveNovels {
  static final _source = Int64(-1501); // Novel.LOCAL_SOURCE_ID
  static const _prefix = 'local://';
  // LocalNovelFiles.LEGACY_EXTRACTED_VOLUME in Chimahon.
  static const _extracted = '__book__';
  final _books = <_Entry, DriveNovelOp>{};
  final _chapters = <_Entry, Map<String, DriveNovelChapterOp>>{};
  final _categories = _DriveCategories('novel');

  void add(DriveDeltaPacket packet) {
    _categories.add(
      packet.novelCategories,
      packet.hasNovelCategoryOrder() ? packet.novelCategoryOrder : null,
      packet.novelCategoryLinks,
    );
    for (final row in packet.novels) {
      if (row.source != _source || !row.url.startsWith(_prefix)) continue;
      final folder = row.url.substring(_prefix.length);
      if (folder.trim().isEmpty || folder.contains('/')) continue;
      _latest(_books, (row.source, row.url), row, (v) => v.updatedAt);
    }
    for (final row in packet.novelChapters) {
      if (row.novelSource != _source) continue;
      final key = (row.novelSource, row.novelUrl);
      final chapters = _chapters.putIfAbsent(key, () => {});
      final old = chapters[row.url];
      if (old == null) {
        chapters[row.url] = row;
      } else if (row.updatedAt >= old.updatedAt) {
        // As in DriveSyncLocalStore, a progress edit retains volume metadata.
        chapters[row.url] = old.deepCopy()
          ..read = row.read
          ..bookmark = row.bookmark
          ..lastPageRead = row.lastPageRead
          ..progress = row.progress
          ..spineIndex = row.spineIndex
          ..totalCharacters = row.totalCharacters > 0
              ? row.totalCharacters
              : old.totalCharacters
          ..updatedAt = row.updatedAt;
      }
    }
  }

  // Keep ambiguous identities in the index so an upload cannot create a
  // second book or apply one bookmark across several volumes. Snapshots may
  // include only the volumes with progress, so also check totalChapters.
  Map<String, _LocalBook?> _index() {
    final result = <String, _LocalBook?>{};
    for (final MapEntry(key: key, value: book) in _books.entries) {
      final id = ChimahonNovelIdentity.stableIdOrNull(
        title: book.title,
        author: book.author,
        fallbackId: book.url.substring(_prefix.length),
      )!;
      final chapters = _chapters[key];
      final volume = chapters?.values.singleOrNull;
      if (result.containsKey(id) ||
          book.totalChapters > 1 ||
          (chapters != null && (volume == null || !_canResume(book, volume)))) {
        result[id] = null;
      } else {
        result[id] = (book: book, volume: volume);
      }
    }
    return result;
  }

  bool _canResume(DriveNovelOp book, DriveNovelChapterOp volume) {
    final prefix = '${book.url}/';
    if (!volume.url.startsWith(prefix)) return false;
    final file = volume.url.substring(prefix.length);
    // BackupNovel narrows both counters to signed 32-bit fields.
    return (file == _extracted || file.toLowerCase().endsWith('.epub')) &&
        volume.spineIndex >= 0 &&
        volume.spineIndex <= 0x7fffffff &&
        volume.lastPageRead >= 0 &&
        volume.lastPageRead <= 0x7fffffff &&
        volume.progress >= 0 &&
        volume.progress <= 1;
  }

  void project(BackupMihon backup) {
    final ids = <String>{};
    for (final category in _categories._ordered) {
      ids.add(category.syncId);
      backup.backupNovelCategories.add(
        BackupNovelCategory(
          id: category.syncId,
          name: category.name,
          flags: category.flags,
          order: Int64(ids.length),
        ),
      );
    }
    for (final MapEntry(key: id, value: entry) in _index().entries) {
      if (entry == null) continue;
      final (:book, :volume) = entry;
      final key = (book.source, book.url);
      backup.backupNovels.add(
        BackupNovel(
          id: id,
          title: book.title,
          author: book.hasAuthor() ? book.author : null,
          cover: book.hasThumbnailUrl() ? book.thumbnailUrl : null,
          lang: book.hasLang() ? book.lang : null,
          categoryIds: _categories._links[key]?.categorySyncIds.where(
            ids.contains,
          ),
          chapterIndex: volume?.spineIndex.toInt(),
          progress: volume?.progress,
          characterCount: volume?.lastPageRead.toInt(),
          lastModified: volume?.updatedAt,
        ),
      );
    }
  }

  void changes(BackupMihon next, DriveDeltaPacket out, Int64 now) {
    // The shared category adapter takes numeric order keys. Give each string
    // ID a unique position even when two merged categories have equal order.
    final orders = <String, Int64>{};
    final existing = {for (final c in _categories._ordered) c.name: c};
    final categories = <BackupCategory>[];
    final sorted = next.backupNovelCategories.sortedBy((c) => c.order.toInt());
    for (final row in sorted) {
      if (row.id.isEmpty || row.id == 'default') continue;
      final order = Int64(categories.length + 1);
      orders[row.id] = order;
      categories.add(
        BackupCategory(
          name: row.name,
          order: order,
          flags: row.hasFlags() ? row.flags : existing[row.name]?.flags,
          hidden: existing[row.name]?.hidden,
        ),
      );
    }
    final ids = _categories.changes(
      categories,
      out.novelCategories,
      (order) => out.novelCategoryOrder = order,
      now,
    );
    final index = _index();
    for (final row in next.backupNovels) {
      final id = ChimahonNovelIdentity.stableIdOrNull(
        title: row.title,
        author: row.author,
        fallbackId: row.id,
      );
      if (id == null ||
          id == '.' ||
          id == '..' ||
          id.contains('/') ||
          id.contains(r'\') ||
          row.chapterIndex < 0 ||
          row.characterCount < 0 ||
          !row.progress.isFinite ||
          row.progress < 0 ||
          row.progress > 1) {
        continue;
      }
      final entry = index[id];
      if (entry == null && index.containsKey(id)) continue;
      final book = entry?.book;
      final prior = entry?.volume;
      final url = book?.url ?? '$_prefix$id';
      final key = (_source, url);
      if (book == null) {
        if (_books.containsKey(key) || _chapters.containsKey(key)) continue;
        out.novels.add(
          DriveNovelOp(
            source: _source,
            url: url,
            isLocal: true,
            localFolder: id,
            title: row.title,
            author: row.hasAuthor() ? row.author : null,
            lang: row.hasLang() ? row.lang : null,
            favorite: true,
            favoriteUpdatedAt: now,
            updatedAt: now,
            totalChapters: Int64.ONE,
          ),
        );
      }
      final membership = row.categoryIds.map((id) => orders[id]).nonNulls;
      if (membership.isNotEmpty) {
        _categories.link(key, membership, ids, out.novelCategoryLinks, now);
      }

      // A remote book without a volume may have a named EPUB that has never
      // been opened. Only newly created books use the extracted-volume URL.
      if (book != null && prior == null) continue;
      final spine = row.hasChapterIndex()
          ? Int64(row.chapterIndex)
          : prior?.spineIndex ?? Int64.ZERO;
      final count = row.hasCharacterCount()
          ? Int64(row.characterCount)
          : prior?.lastPageRead ?? Int64.ZERO;
      final progress = row.hasProgress()
          ? row.progress
          : prior?.progress ?? 0.0;
      if (prior != null &&
          (row.lastModified <= prior.updatedAt ||
              (prior.spineIndex == spine &&
                  prior.progress == progress &&
                  prior.lastPageRead == count))) {
        continue;
      }
      final volume =
          prior?.deepCopy() ??
          DriveNovelChapterOp(
            novelSource: _source,
            novelUrl: url,
            url: '$url/$_extracted',
            name: row.title,
            chapterNumber: 1,
          );
      out.novelChapters.add(
        volume
          ..spineIndex = spine
          ..progress = progress
          ..lastPageRead = count
          ..updatedAt = _editTime(row.lastModified, prior?.updatedAt, now),
      );
    }
  }
}
