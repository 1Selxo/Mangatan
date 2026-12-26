import 'package:isar_community/isar.dart';
import 'package:mangayomi/utils/extensions/manga_extensions.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/track.dart';
import 'package:mangayomi/services/epub_chapter_metadata.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:mangayomi/main.dart';
import 'package:mangayomi/models/download.dart';
part 'library_filter_provider.g.dart';

/// Sorts unread counts while keeping fully-read entries at the end.
///
/// Mihon treats zero as an inactive value for this sort: reversing the sort
/// changes the order of entries with unread chapters, but does not promote
/// entries with nothing unread above them.
List<T> sortByUnreadCount<T>(
  Iterable<T> values, {
  required int Function(T value) unreadCountOf,
  bool descending = false,
}) {
  final sorted = values.toList();
  final counts = <T, int>{
    for (final value in sorted) value: unreadCountOf(value),
  };
  sorted.sort((a, b) {
    final aCount = counts[a]!;
    final bCount = counts[b]!;
    if (aCount == 0 && bCount != 0) return 1;
    if (bCount == 0 && aCount != 0) return -1;
    return descending ? bCount.compareTo(aCount) : aCount.compareTo(bCount);
  });
  return sorted;
}

/// [MangaExtensions.unreadChaptersCount] for many entries, reading the
/// hidden-scanlator settings once instead of once per entry.
int Function(Manga manga) unreadChaptersCounter() {
  final hiddenScanlators = hiddenScanlatorsByManga();
  return (manga) => manga.unreadChaptersCountWith(hiddenScanlators[manga.id]);
}

class _TabEntriesCache {
  _TabEntriesCache(this.settings, List<Manga> entries) {
    // Preserve input order, including when this is the filtered app-bar list.
    // A repeated category ID still places an entry in the tab just once.
    for (final entry in entries) {
      final ids = entry.categories;
      if (ids == null || ids.isEmpty) {
        uncategorized.add(entry);
      } else {
        for (final id in ids.length == 1 ? ids : ids.toSet()) {
          byTab.putIfAbsent(id, () => []).add(entry);
        }
      }
    }
  }

  final Settings settings;
  final uncategorized = <Manga>[];
  final byTab = <int?, List<Manga>>{};
}

final _tabEntries = Expando<_TabEntriesCache>('libraryTabEntries');

/// The entries of one library tab: those in [categoryId], or with
/// [withoutCategories] those that have no category.
///
/// Groups a snapshot once, even when every tab needs a count. The filter
/// provider below is keyed by its list, so rebuilding a tab with the same
/// [all] and [settings] also reuses its filtered result.
List<Manga> libraryTabEntries(
  List<Manga> all,
  Settings settings, {
  int? categoryId,
  bool withoutCategories = false,
}) {
  var cache = _tabEntries[all];
  if (cache == null || !identical(cache.settings, settings)) {
    cache = _tabEntries[all] = _TabEntriesCache(settings, all);
  }
  if (withoutCategories) return cache.uncategorized;
  return cache.byTab.putIfAbsent(categoryId, () => []);
}

/// Pre-fetches all downloaded chapter IDs in a single Isar query.
/// Returns a [Set<int>] for O(1) lookup instead of per-chapter queries.
@riverpod
Stream<Set<int>> downloadedChapterIds(Ref ref) {
  return isar.downloads
      .filter()
      .isDownloadEqualTo(true)
      .idProperty()
      .watch(fireImmediately: true)
      .map((ids) => ids.toSet());
}

/// Pre-fetches all manga IDs that have at least one tracking entry.
@riverpod
Set<int> trackedMangaIds(Ref ref) {
  return isar.tracks
      .where()
      .mangaIdProperty()
      .findAllSync()
      .whereType<int>()
      .toSet();
}

/// Filters and sorts a list of [Manga] based on library filter/sort settings.
@riverpod
List<Manga> filteredLibraryManga(
  Ref ref, {
  required List<Manga> data,
  required int downloadFilterType,
  required int unreadFilterType,
  required int startedFilterType,
  required int bookmarkedFilterType,
  required int completedFilterType,
  required int trackingFilterType,
  required int sortType,
  required bool downloadedOnly,
  required String searchQuery,
  required bool ignoreFiltersOnSearch,
  required List<String> sourceIds,
}) {
  final keywords = searchQuery.isEmpty
      ? null
      : searchQuery
            .toLowerCase()
            .split(',')
            .map((k) => k.trim())
            .where((k) => k.isNotEmpty)
            .toList(growable: false);
  final searchOnly = keywords != null && ignoreFiltersOnSearch;

  // Download badges watch their own stream. Only invalidate a whole
  // filtered list on a download change if its membership depends on it.
  final downloadedIds =
      !searchOnly && (downloadedOnly || downloadFilterType != 0)
      ? ref.watch(downloadedChapterIdsProvider).asData?.value ?? const <int>{}
      : const <int>{};
  final trackedIds = !searchOnly && trackingFilterType != 0
      ? ref.watch(trackedMangaIdsProvider)
      : const <int>{};

  var mangas = data.where((element) {
    // Exclude entries using their metadata before loading chapter links.
    if (keywords != null && !_matchesSearchQuery(element, keywords)) {
      return false;
    }
    if (searchOnly) return true;

    // Filter by completed status
    if (completedFilterType == 1) {
      if (element.status != Status.completed) return false;
    } else if (completedFilterType == 2) {
      if (element.status == Status.completed) return false;
    }

    // Filter by tracking
    if (trackingFilterType == 1) {
      if (element.id == null || !trackedIds.contains(element.id)) {
        return false;
      }
    } else if (trackingFilterType == 2) {
      if (element.id != null && trackedIds.contains(element.id)) {
        return false;
      }
    }

    // Filter by source
    if (sourceIds.isNotEmpty) {
      if (element.source == null || !sourceIds.contains(element.source)) {
        return false;
      }
    }

    // Loaded only when a filter below reads them: loading every entry's
    // chapters is most of the cost when no chapter filter is active.
    late final chapters = userFacingChapters(element);
    // Filter by download — uses Set lookup instead of per-chapter Isar query
    if (downloadFilterType == 1 || downloadedOnly) {
      final hasDownloaded = chapters.any(
        (chap) => chap.id != null && downloadedIds.contains(chap.id),
      );
      if (!hasDownloaded) return false;
    } else if (downloadFilterType == 2) {
      final allNotDownloaded = chapters.every(
        (chap) => chap.id == null || !downloadedIds.contains(chap.id),
      );
      if (!allNotDownloaded) return false;
    }

    // Filter by unread or started
    if (unreadFilterType == 1 || startedFilterType == 1) {
      final hasUnread = chapters.any((chap) => !chap.isRead!);
      if (!hasUnread) return false;
    } else if (unreadFilterType == 2 || startedFilterType == 2) {
      final allRead = chapters.every((chap) => chap.isRead!);
      if (!allRead) return false;
    }

    // Filter by bookmarked
    if (bookmarkedFilterType == 1) {
      final hasBookmarked = chapters.any((chap) => chap.isBookmarked!);
      if (!hasBookmarked) return false;
    } else if (bookmarkedFilterType == 2) {
      final allNotBookmarked = chapters.every((chap) => !chap.isBookmarked!);
      if (!allNotBookmarked) return false;
    }

    return true;
  }).toList();

  // Sort
  if (mangas.isNotEmpty) {
    if (sortType == 3) {
      final unreadCounts = <int, int>{};
      final unreadCountOf = unreadChaptersCounter();
      for (final manga in mangas) {
        if (manga.id != null) {
          // Scanlator-aware unread count (respects the per-manga filter).
          unreadCounts[manga.id!] = unreadCountOf(manga);
        }
      }
      mangas = sortByUnreadCount(
        mangas,
        unreadCountOf: (manga) =>
            manga.id != null ? (unreadCounts[manga.id] ?? 0) : 0,
      );
    } else if (sortType == 4) {
      final totalCounts = <int, int>{};
      for (final manga in mangas) {
        if (manga.id != null) {
          totalCounts[manga.id!] = userFacingChapters(manga).length;
        }
      }
      mangas.sort((a, b) {
        final aVal = a.id != null ? (totalCounts[a.id] ?? 0) : 0;
        final bVal = b.id != null ? (totalCounts[b.id] ?? 0) : 0;
        return aVal.compareTo(bVal);
      });
    } else if (sortType == 5) {
      if (mangas.length < 2) return mangas;
      // Building the visible chapter list can include ordering EPUB
      // navigation rows. Do that once per entry, outside the comparator.
      final dates = {
        for (final manga in mangas)
          manga: userFacingChapters(manga).lastOrNull?.dateUpload ?? '',
      };
      mangas.sort((a, b) => dates[a]!.compareTo(dates[b]!));
    } else {
      mangas.sort((a, b) {
        switch (sortType) {
          case 0:
            return a.name!.compareTo(b.name!);
          case 1:
            return a.lastRead!.compareTo(b.lastRead!);
          case 2:
            return a.lastUpdate?.compareTo(b.lastUpdate ?? 0) ?? 0;
          case 6:
            return a.dateAdded?.compareTo(b.dateAdded ?? 0) ?? 0;
          default:
            return 0;
        }
      });
    }
  }

  return mangas;
}

bool _matchesSearchQuery(Manga manga, List<String> keywords) {
  bool matches(String? field) {
    final text = field?.toLowerCase();
    return text != null && keywords.any(text.contains);
  }

  return matches(manga.name) ||
      matches(manga.source) ||
      (manga.genre?.any(matches) ?? false);
}
