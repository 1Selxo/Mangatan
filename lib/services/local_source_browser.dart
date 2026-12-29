import 'package:isar_community/isar.dart';
import 'package:mangayomi/eval/model/m_manga.dart';
import 'package:mangayomi/eval/model/m_pages.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/repositories/manga_repository.dart';

const localSourcePageSize = 50;

/// A local result already exists in the database. Its title can be shared by
/// different directories, and trimming it for display must not change its ID.
class LocalSourceEntry extends MManga {
  LocalSourceEntry(this.mangaId, String name) : super(name: name);

  final int mangaId;
}

Future<MPages> loadLocalSourcePage(
  Isar database, {
  required ItemType itemType,
  required int page,
  String query = '',
  bool latest = false,
}) async {
  // Keep these projections in one snapshot. Scanning a folder between the
  // reads must not shift an ID onto a different title. Full records can
  // include megabytes of cover data and are unnecessary for pagination.
  final (names, ids, dates) = await database.txn(() async {
    final rows = MangaRepository.localSourceQuery(database, itemType);
    return (
      await rows.nameProperty().findAll(),
      await rows.idProperty().findAll(),
      latest ? await rows.dateAddedProperty().findAll() : null,
    );
  });
  return buildLocalSourcePage(
    names,
    ids: ids,
    latestDates: dates,
    page: page,
    query: query,
  );
}

Future<Manga?> resolveLocalSourceEntry(
  Isar database,
  MManga entry,
  ItemType itemType,
) async {
  if (entry is LocalSourceEntry) {
    final stored = await database.mangas.get(entry.mangaId);
    // A folder may have been removed while Browse was open. Do not redirect
    // to a namesake or recreate an empty row in that case.
    return stored?.itemType == itemType ? stored : null;
  }
  return MangaRepository.localSourceQuery(
    database,
    itemType,
  ).nameEqualTo(entry.name).findFirst();
}

/// Builds a stable page for the built-in local source.
///
/// Isar's database-level string sort and offset can produce inconsistent
/// pages for nullable Unicode titles, especially when an ASCII digit prefix is
/// mixed with Japanese titles. Sorting the complete local result set here
/// keeps every title in one deterministic order before pagination is applied.
MPages buildLocalSourcePage(
  Iterable<String?> names, {
  List<int>? ids,
  List<int?>? latestDates,
  required int page,
  String query = '',
  int pageSize = localSourcePageSize,
}) {
  final normalizedQuery = query.trim().toLowerCase();
  final filtered = <({String name, String folded, int? id, int added})>[];
  for (final (index, raw) in names.indexed) {
    final name = raw?.trim() ?? '';
    if (name.isEmpty) continue;
    final folded = name.toLowerCase();
    if (!folded.contains(normalizedQuery)) continue;
    filtered.add((
      name: name,
      folded: folded,
      id: ids?[index],
      added: latestDates?[index] ?? 0,
    ));
  }

  filtered.sort((a, b) {
    // Isar treats the primary key separately from indexed properties, so
    // sorting on ID as a tiebreaker must happen before slicing in Dart.
    if (latestDates != null) {
      final date = b.added.compareTo(a.added);
      return date != 0 ? date : (b.id ?? 0).compareTo(a.id ?? 0);
    }
    final folded = a.folded.compareTo(b.folded);
    if (folded != 0) return folded;
    final title = a.name.compareTo(b.name);
    return title != 0 ? title : (a.id ?? 0).compareTo(b.id ?? 0);
  });

  final effectivePage = page < 1 ? 1 : page;
  final effectivePageSize = pageSize < 1 ? localSourcePageSize : pageSize;
  final start = (effectivePage - 1) * effectivePageSize;
  if (start >= filtered.length) {
    return MPages(list: const [], hasNextPage: false);
  }
  final end = (start + effectivePageSize).clamp(0, filtered.length);
  final items = filtered.sublist(start, end);

  return MPages(
    list: [
      for (final item in items)
        if (item.id case final id?)
          LocalSourceEntry(id, item.name)
        else
          MManga(name: item.name),
    ],
    hasNextPage: end < filtered.length,
  );
}
