import 'package:isar_community/isar.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/download.dart';
import 'package:mangayomi/models/history.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/track.dart';
import 'package:mangayomi/models/update.dart';

/// Relative entry URLs are only meaningful within a source and language.
/// A device-local extension row ID is not portable between installations.
typedef NativeSeriesKey = (ItemType, String, String, String, String);

NativeSeriesKey nativeSeriesKey(Manga entry) {
  final mihon = entry.mihonSourceId?.trim() ?? '';
  final link = entry.link?.trim() ?? '';
  return (
    entry.itemType,
    mihon.isEmpty ? entry.source?.trim().toLowerCase() ?? '' : 'mihon:$mihon',
    mihon.isEmpty ? entry.lang?.trim().toLowerCase() ?? '' : '',
    link,
    link.isEmpty ? (entry.sourceTitle ?? entry.name ?? '').trim() : '',
  );
}

typedef _ChapterKey = (int, String, String?, String?);

_ChapterKey _chapterKey(Chapter chapter, int mangaId) {
  final url = chapter.url?.trim() ?? '';
  return (
    mangaId,
    url,
    url.isEmpty ? chapter.name : null,
    url.isEmpty ? chapter.scanlator : null,
  );
}

/// A missing section means the user excluded it. An explicit empty list
/// replaces that section with no rows. Replacing a parent table also clears
/// Isar links, so retain and relink omitted rows for surviving titles.
class NativeLibraryRestore {
  NativeLibraryRestore({
    this.manga,
    this.chapters,
    this.downloads,
    this.history,
    this.updates,
    this.tracks,
  });

  final List<Manga>? manga;
  List<Chapter>? chapters;
  List<Download>? downloads;
  List<History>? history;
  List<Update>? updates;
  List<Track>? tracks;

  void retainOmittedSections(Isar db) {
    if (manga == null && chapters == null) return;
    final relinkChapters = downloads == null || history == null;
    final relinkSeries =
        chapters == null || tracks == null || relinkChapters || updates == null;
    Map<int, int>? seriesIds;
    if (manga != null && relinkSeries) {
      final newIds = {
        for (final m in manga!)
          if (m.id != null) nativeSeriesKey(m): m.id!,
      };
      seriesIds = {
        for (final m in db.mangas.where().findAllSync())
          if (newIds[nativeSeriesKey(m)] case final newId?) m.id!: newId,
      };
    }
    int? targetSeries(int? id) => seriesIds == null ? id : seriesIds[id];
    if (tracks == null && manga != null) {
      tracks = [
        for (final track in db.tracks.where().findAllSync())
          if (targetSeries(track.mangaId) case final id?) track..mangaId = id,
      ];
    }
    updates ??= [
      for (final update in db.updates.where().findAllSync())
        if (targetSeries(update.mangaId) case final id?) update..mangaId = id,
    ];
    if (chapters != null && !relinkChapters) return;

    final previous = db.chapters.where().findAllSync();
    final chapterIds = <int, int>{};
    if (chapters == null) {
      chapters = [
        for (final chapter in previous)
          if (targetSeries(chapter.mangaId) case final id?)
            chapter..mangaId = id,
      ];
      for (final chapter in chapters!) {
        chapterIds[chapter.id!] = chapter.id!;
      }
    } else {
      final newIds = {
        for (final chapter in chapters!)
          if (chapter.id != null && chapter.mangaId != null)
            _chapterKey(chapter, chapter.mangaId!): chapter.id!,
      };
      for (final chapter in previous) {
        final parent = targetSeries(chapter.mangaId);
        if (parent == null) continue;
        final id = newIds[_chapterKey(chapter, parent)];
        if (id != null) chapterIds[chapter.id!] = id;
      }
    }
    downloads ??= [
      for (final download in db.downloads.where().findAllSync())
        if (chapterIds[download.id] case final id?)
          Download.fromJson(download.toJson())..id = id,
    ];
    history ??= [
      for (final row in db.historys.where().findAllSync())
        if (targetSeries(row.mangaId) case final parent?)
          if (chapterIds[row.chapterId] case final chapter?)
            row
              ..mangaId = parent
              ..chapterId = chapter,
    ];
  }
}
