import 'dart:convert';
import 'dart:typed_data';

import 'package:collection/collection.dart';
import 'package:crypto/crypto.dart';
import 'package:fixnum/fixnum.dart';
import 'package:mangayomi/models/proto/BackupAnime.pb.dart';
import 'package:mangayomi/models/proto/BackupCategory.pb.dart';
import 'package:mangayomi/models/proto/BackupChapter.pb.dart';
import 'package:mangayomi/models/proto/BackupEpisode.pb.dart';
import 'package:mangayomi/models/proto/BackupHistory.pb.dart';
import 'package:mangayomi/models/proto/BackupManga.pb.dart';
import 'package:mangayomi/models/proto/BackupMihon.pb.dart';
import 'package:mangayomi/models/proto/BackupNovel.pb.dart';
import 'package:mangayomi/models/proto/BackupTracking.pb.dart';
import 'package:mangayomi/models/proto/DriveSync.pb.dart';
import 'package:mangayomi/services/sync/chimahon_anime_seasons.dart';
import 'package:mangayomi/services/sync/chimahon_drive_catalogue.dart';
import 'package:mangayomi/services/sync/chimahon_drive_extras.dart';
import 'package:mangayomi/services/sync/chimahon_drive_preferences.dart';
import 'package:mangayomi/services/sync/chimahon_sync_codec.dart';
import 'package:mangayomi/utils/chimahon_novel_identity.dart';
import 'package:protobuf/protobuf.dart';

part 'chimahon_drive_categories.dart';
part 'chimahon_drive_novels.dart';
part 'chimahon_drive_related.dart';

typedef _Entry = (Int64, String);
typedef _Child = (_Entry, String);

// The backup merger compares SQLite seconds. Drive entity clocks use
// milliseconds. Keep the original precision in the log until a local edit.
Int64 _seconds(Int64 value) => value >= 100000000000 ? value ~/ 1000 : value;
Int64 _millis(Int64 value) =>
    value > 0 && value < 100000000000 ? value * 1000 : value;

Int64 _editTime(Int64 value, Int64? prior, Int64 now) {
  final time = _millis(value);
  if (time > 0 && (prior == null || time > prior)) return time;
  if (prior != null && prior >= now) return prior + 1;
  return now;
}

void _latest<K, V>(Map<K, V> rows, K key, V incoming, Int64 Function(V) clock) {
  final old = rows[key];
  if (old == null || clock(incoming) >= clock(old)) rows[key] = incoming;
}

/// Fold the ordered snapshot and delta files into the envelope understood by
/// the existing merge, preview and safety code. Keep operations by portable
/// identity so a progress-only delta can arrive separately from its parent.
/// Upload only changed operations. A missing row never implies deletion.
class ChimahonDrivePackets {
  final _mangas = <_Entry, DriveMangaOp>{};
  final _custom = <_Entry, DriveCustomMangaInfoOp>{};
  final _animes = <_Entry, DriveAnimeOp>{};
  final _chapters = <_Child, DriveChapterOp>{};
  final _episodes = <_Child, DriveEpisodeOp>{};
  final _mangaCategories = _DriveCategories('manga');
  final _animeCategories = _DriveCategories('anime');
  final _mangaRelated = _DriveRelated();
  final _animeRelated = _DriveRelated();
  final _novels = _DriveNovels();
  final _preferences = ChimahonDrivePreferences();
  final _catalogue = ChimahonDriveCatalogue();
  final _extras = ChimahonDriveExtras();

  static DriveDeltaPacket decode(List<int> bytes) {
    try {
      final data = ChimahonSyncCodec.decodeGzip(bytes);
      final packet = DriveDeltaPacket.create()
        ..mergeFromCodedBufferReader(
          CodedBufferReader(
            data,
            sizeLimit: ChimahonSyncCodec.defaultSizeLimit,
          ),
        )
        ..check();
      _validate(packet);
      return packet;
    } catch (error) {
      throw ChimahonSyncFormatException('Invalid Chimahon Drive packet', error);
    }
  }

  static void _validate(DriveDeltaPacket packet) {
    if (packet.schemaVersion != 2 ||
        packet.deviceId.trim().isEmpty ||
        packet.seq <= 0 ||
        packet.createdAt < 0) {
      throw const ChimahonSyncFormatException(
        'Unsupported Chimahon Drive packet header',
      );
    }
  }

  static Uint8List encode(DriveDeltaPacket packet) {
    _validate(packet);
    packet.check();
    return const ChimahonSyncCodec().encodeProtobufBytes(
      packet.writeToBuffer(),
      format: ChimahonSyncWireFormat.gzipProtobuf,
    );
  }

  void add(DriveDeltaPacket packet) {
    _validate(packet);
    for (final row in packet.customMangaInfos) {
      _latest(
        _custom,
        (row.mangaSource, row.mangaUrl),
        row,
        (v) => v.updatedAt,
      );
    }
    for (final row in packet.mangas) {
      final key = (row.source, row.url);
      final old = _mangas[key];
      if (old == null) {
        _mangas[key] = row;
        continue;
      }
      final meta = row.updatedAt >= old.updatedAt ? row : old;
      final fav = row.favoriteUpdatedAt >= old.favoriteUpdatedAt ? row : old;
      _mangas[key] = identical(meta, fav)
          ? meta
          : (meta.deepCopy()
              ..favorite = fav.favorite
              ..favoriteUpdatedAt = fav.favoriteUpdatedAt);
    }
    for (final row in packet.animes) {
      final key = (row.source, row.url);
      final old = _animes[key];
      if (old == null) {
        _animes[key] = row;
        continue;
      }
      final meta = row.updatedAt >= old.updatedAt ? row : old;
      final fav = row.favoriteUpdatedAt >= old.favoriteUpdatedAt ? row : old;
      _animes[key] = identical(meta, fav)
          ? meta
          : (meta.deepCopy()
              ..favorite = fav.favorite
              ..favoriteUpdatedAt = fav.favoriteUpdatedAt);
    }
    for (final row in packet.chapters) {
      final key = ((row.mangaSource, row.mangaUrl), row.url);
      final old = _chapters[key];
      if (old == null) {
        _chapters[key] = row;
      } else if (row.updatedAt >= old.updatedAt) {
        // Chimahon updates progress on existing rows, preserving the original
        // chapter metadata even if a later operation has omitted those fields.
        final next = old.deepCopy()
          ..read = row.read
          ..bookmark = row.bookmark
          ..lastPageRead = row.lastPageRead
          ..updatedAt = row.updatedAt;
        if (row.hasMemo()) {
          next.memo = row.memo;
        } else {
          next.clearMemo();
        }
        _chapters[key] = next;
      }
    }
    for (final row in packet.episodes) {
      final key = ((row.animeSource, row.animeUrl), row.url);
      final old = _episodes[key];
      if (old == null) {
        _episodes[key] = row;
      } else if (row.updatedAt >= old.updatedAt) {
        _episodes[key] = old.deepCopy()
          ..seen = row.seen
          ..bookmark = row.bookmark
          ..fillermark = row.fillermark
          ..lastSecondSeen = row.lastSecondSeen
          ..totalSeconds = row.totalSeconds
          ..updatedAt = row.updatedAt;
      }
    }
    _mangaCategories.add(
      packet.mangaCategories,
      packet.hasMangaCategoryOrder() ? packet.mangaCategoryOrder : null,
      packet.mangaCategoryLinks,
    );
    _animeCategories.add(
      packet.animeCategories,
      packet.hasAnimeCategoryOrder() ? packet.animeCategoryOrder : null,
      packet.animeCategoryLinks,
    );
    _mangaRelated.add(
      packet.mangaHistory,
      packet.mangaTracks,
      packet.mangaExcludedScanlators,
    );
    _animeRelated.add(
      packet.animeHistory,
      packet.animeTracks,
      packet.animeExcludedScanlators,
    );
    _novels.add(packet);
    _preferences.add(packet);
    _catalogue.add(packet);
    _extras.add(packet);
  }

  BackupMihon toBackup() {
    final backup = BackupMihon();
    final mangaOrders = _mangaCategories.project(backup.backupCategories);
    final animeOrders = _animeCategories.project(backup.backupAnimeCategories);
    final mangas = <_Entry, BackupManga>{};
    for (final MapEntry(key: key, value: row) in _mangas.entries) {
      final custom = _custom[key];
      mangas[key] = BackupManga(
        source: row.source,
        url: row.url,
        title: row.title,
        customTitle: custom != null && !custom.deleted && custom.hasTitle()
            ? custom.title
            : null,
        artist: row.hasArtist() ? row.artist : null,
        author: row.hasAuthor() ? row.author : null,
        description: row.hasDescription() ? row.description : null,
        genre: row.hasGenre()
            ? row.genre.split(', ').where((g) => g.isNotEmpty)
            : null,
        status: row.status.toInt(),
        thumbnailUrl: row.hasThumbnailUrl() ? row.thumbnailUrl : null,
        favorite: row.favorite,
        favoriteModifiedAt: _seconds(row.favoriteUpdatedAt),
        dateAdded: row.dateAdded,
        viewerFlags: row.viewerFlags.toInt(),
        chapterFlags: row.chapterFlags.toInt(),
        notes: row.notes,
        memo: row.hasMemo() ? utf8.encode(row.memo) : null,
        lastModifiedAt: _seconds(row.updatedAt),
        categories: _mangaCategories.memberships(key, mangaOrders),
      );
    }
    for (final MapEntry(key: (key, _), value: row) in _chapters.entries) {
      mangas[key]?.chapters.add(
        BackupChapter(
          url: row.url,
          name: row.name,
          scanlator: row.hasScanlator() ? row.scanlator : null,
          read: row.read,
          bookmark: row.bookmark,
          lastPageRead: row.lastPageRead,
          dateFetch: row.dateFetch,
          dateUpload: row.dateUpload,
          chapterNumber: row.chapterNumber,
          sourceOrder: row.sourceOrder,
          memo: row.hasMemo() ? utf8.encode(row.memo) : null,
          lastModifiedAt: _seconds(row.updatedAt),
        ),
      );
    }
    _mangaRelated.project(
      (key) => mangas[key]?.history,
      (key) => mangas[key]?.tracking,
      (key) => mangas[key]?.excludedScanlators,
    );
    backup.backupManga.addAll(mangas.values);

    final animes = <_Entry, BackupAnime>{};
    final ids = <_Entry, Int64>{};
    for (final key in _animes.keys) {
      ids[key] = Int64(ids.length + 1);
    }
    for (final MapEntry(key: key, value: row) in _animes.entries) {
      animes[key] = BackupAnime(
        source: row.source,
        url: row.url,
        title: row.title,
        artist: row.hasArtist() ? row.artist : null,
        author: row.hasAuthor() ? row.author : null,
        description: row.hasDescription() ? row.description : null,
        genre: row.hasGenre()
            ? row.genre.split(', ').where((g) => g.isNotEmpty)
            : null,
        status: row.status.toInt(),
        thumbnailUrl: row.hasThumbnailUrl() ? row.thumbnailUrl : null,
        favorite: row.favorite,
        favoriteModifiedAt: _seconds(row.favoriteUpdatedAt),
        dateAdded: row.dateAdded,
        viewerFlags: row.viewerFlags.toInt(),
        episodeFlags: row.episodeFlags.toInt(),
        fetchType: row.fetchType.toInt(),
        id: ids[key],
        parentId: row.hasParentUrl()
            ? ids[(
                row.hasParentSource() ? row.parentSource : row.source,
                row.parentUrl,
              )]
            : null,
        seasonFlags: row.seasonFlags,
        seasonNumber: row.seasonNumber,
        seasonSourceOrder: row.seasonSourceOrder,
        lastModifiedAt: _seconds(row.updatedAt),
        categories: _animeCategories.memberships(key, animeOrders),
      );
    }
    for (final MapEntry(key: (key, _), value: row) in _episodes.entries) {
      animes[key]?.episodes.add(
        BackupEpisode(
          url: row.url,
          name: row.name,
          scanlator: row.hasScanlator() ? row.scanlator : null,
          seen: row.seen,
          bookmark: row.bookmark,
          fillermark: row.fillermark,
          lastSecondSeen: row.lastSecondSeen,
          totalSeconds: row.totalSeconds,
          dateFetch: row.dateFetch,
          dateUpload: row.dateUpload,
          episodeNumber: row.episodeNumber,
          sourceOrder: row.sourceOrder,
          lastModifiedAt: _seconds(row.updatedAt),
        ),
      );
    }
    _animeRelated.project(
      (key) => animes[key]?.history,
      (key) => animes[key]?.tracking,
      (key) => animes[key]?.excludedScanlators,
    );
    backup.backupAnime.addAll(animes.values);
    _novels.project(backup);
    _preferences.project(backup);
    _catalogue.project(backup);
    _extras.project(backup);
    return backup;
  }

  DriveDeltaPacket? changes(
    BackupMihon next, {
    required String deviceId,
    required int seq,
    required int createdAt,
    required bool isSnapshot,
  }) {
    final now = Int64(createdAt);
    final out = DriveDeltaPacket();
    final mangaLinks = _mangaCategories.changes(
      next.backupCategories,
      out.mangaCategories,
      (order) => out.mangaCategoryOrder = order,
      now,
    );
    final animeLinks = _animeCategories.changes(
      next.backupAnimeCategories,
      out.animeCategories,
      (order) => out.animeCategoryOrder = order,
      now,
    );
    for (final row in next.backupManga) {
      final key = (row.source, row.url);
      final old = _mangas[key];
      final favorite = !row.hasFavorite() || row.favorite;
      final metaChanged =
          old == null ||
          row.title != old.title ||
          row.artist != old.artist ||
          row.author != old.author ||
          row.description != old.description ||
          row.genre.join(', ') != old.genre ||
          row.status != old.status.toInt() ||
          row.thumbnailUrl != old.thumbnailUrl ||
          row.notes != old.notes ||
          !const ListEquality<int>().equals(row.memo, utf8.encode(old.memo));
      if (metaChanged || old.favorite != favorite) {
        final op =
            old?.deepCopy() ?? DriveMangaOp(source: row.source, url: row.url);
        if (metaChanged) {
          op
            ..title = row.title
            ..status = Int64(row.status)
            ..dateAdded = row.dateAdded
            ..notes = row.notes
            ..updatedAt = _editTime(row.lastModifiedAt, old?.updatedAt, now);
          if (row.hasArtist()) op.artist = row.artist;
          if (row.hasAuthor()) op.author = row.author;
          if (row.hasDescription()) op.description = row.description;
          if (row.genre.isNotEmpty) op.genre = row.genre.join(', ');
          if (row.hasThumbnailUrl()) op.thumbnailUrl = row.thumbnailUrl;
          if (row.hasViewerFlags()) op.viewerFlags = Int64(row.viewerFlags);
          if (row.hasChapterFlags()) op.chapterFlags = Int64(row.chapterFlags);
          if (row.hasMemo()) op.memo = utf8.decode(row.memo);
        }
        if (old == null || old.favorite != favorite) {
          op
            ..favorite = favorite
            ..favoriteUpdatedAt = _editTime(
              row.favoriteModifiedAt,
              old?.favoriteUpdatedAt,
              now,
            );
        }
        out.mangas.add(op);
      }
      // The custom info op replaces a complete override set on Android.
      // Copy its unmodelled overrides, and never infer a removal from the
      // absence of a custom title in the local projection.
      final priorInfo = _custom[key];
      if (row.hasCustomTitle() &&
          row.customTitle.isNotEmpty &&
          priorInfo?.deleted != true &&
          row.customTitle != priorInfo?.title) {
        final info =
            priorInfo?.deepCopy() ??
            DriveCustomMangaInfoOp(mangaSource: row.source, mangaUrl: row.url);
        out.customMangaInfos.add(
          info
            ..title = row.customTitle
            ..updatedAt = _editTime(
              row.lastModifiedAt,
              priorInfo?.updatedAt,
              now,
            ),
        );
      }
      _mangaCategories.link(
        key,
        row.categories,
        mangaLinks,
        out.mangaCategoryLinks,
        now,
      );
      _mangaRelated.changes(
        key,
        row.history,
        row.tracking,
        out.mangaHistory,
        out.mangaTracks,
        now,
      );
      for (final c in row.chapters) {
        final prior = _chapters[(key, c.url)];
        // As in Chimahon, avoid uploading the entire cached source catalogue.
        // An explicit reset of a known chapter must still be emitted.
        if (prior == null &&
            !c.read &&
            !c.bookmark &&
            c.lastPageRead <= 0 &&
            c.memo.isEmpty) {
          continue;
        }
        if (prior != null &&
            prior.read == c.read &&
            prior.bookmark == c.bookmark &&
            prior.lastPageRead == c.lastPageRead &&
            const ListEquality<int>().equals(c.memo, utf8.encode(prior.memo))) {
          continue;
        }
        final op =
            prior?.deepCopy() ??
            DriveChapterOp(
              mangaSource: row.source,
              mangaUrl: row.url,
              url: c.url,
              name: c.name,
              scanlator: c.hasScanlator() ? c.scanlator : null,
              chapterNumber: c.hasChapterNumber() ? c.chapterNumber : null,
              sourceOrder: c.sourceOrder,
              dateFetch: c.dateFetch,
              dateUpload: c.dateUpload,
            );
        op
          ..read = c.read
          ..bookmark = c.bookmark
          ..lastPageRead = c.lastPageRead
          ..updatedAt = _editTime(c.lastModifiedAt, prior?.updatedAt, now);
        if (c.hasMemo()) op.memo = utf8.decode(c.memo);
        out.chapters.add(op);
      }
    }
    final parents = chimahonSeasonParents(next.backupAnime);
    for (final row in next.backupAnime) {
      final key = (row.source, row.url);
      final old = _animes[key];
      final favorite = !row.hasFavorite() || row.favorite;
      final parent = parents[row];
      final metaChanged =
          old == null ||
          row.title != old.title ||
          row.artist != old.artist ||
          row.author != old.author ||
          row.description != old.description ||
          row.genre.join(', ') != old.genre ||
          row.status != old.status.toInt() ||
          row.thumbnailUrl != old.thumbnailUrl ||
          (parent != null &&
              (parent.source != old.parentSource ||
                  parent.url != old.parentUrl));
      if (metaChanged || old.favorite != favorite) {
        final op =
            old?.deepCopy() ?? DriveAnimeOp(source: row.source, url: row.url);
        if (metaChanged) {
          op
            ..title = row.title
            ..status = Int64(row.status)
            ..dateAdded = row.dateAdded
            ..updatedAt = _editTime(row.lastModifiedAt, old?.updatedAt, now);
          if (row.hasArtist()) op.artist = row.artist;
          if (row.hasAuthor()) op.author = row.author;
          if (row.hasDescription()) op.description = row.description;
          if (row.genre.isNotEmpty) op.genre = row.genre.join(', ');
          if (row.hasThumbnailUrl()) op.thumbnailUrl = row.thumbnailUrl;
          if (row.hasViewerFlags()) op.viewerFlags = Int64(row.viewerFlags);
          if (row.hasEpisodeFlags()) op.episodeFlags = Int64(row.episodeFlags);
          if (row.hasFetchType()) op.fetchType = Int64(row.fetchType);
          if (row.hasSeasonFlags()) op.seasonFlags = row.seasonFlags;
          if (row.hasSeasonNumber()) op.seasonNumber = row.seasonNumber;
          if (row.hasSeasonSourceOrder()) {
            op.seasonSourceOrder = row.seasonSourceOrder;
          }
          if (parent != null) {
            op
              ..parentSource = parent.source
              ..parentUrl = parent.url;
          }
        }
        if (old == null || old.favorite != favorite) {
          op
            ..favorite = favorite
            ..favoriteUpdatedAt = _editTime(
              row.favoriteModifiedAt,
              old?.favoriteUpdatedAt,
              now,
            );
        }
        out.animes.add(op);
      }
      _animeCategories.link(
        key,
        row.categories,
        animeLinks,
        out.animeCategoryLinks,
        now,
      );
      _animeRelated.changes(
        key,
        row.history,
        row.tracking,
        out.animeHistory,
        out.animeTracks,
        now,
      );
      for (final e in row.episodes) {
        final prior = _episodes[(key, e.url)];
        if (prior == null &&
            !e.seen &&
            !e.bookmark &&
            !e.fillermark &&
            e.lastSecondSeen <= 0) {
          continue;
        }
        if (prior != null &&
            prior.seen == e.seen &&
            prior.bookmark == e.bookmark &&
            prior.lastSecondSeen == e.lastSecondSeen &&
            prior.fillermark == e.fillermark &&
            prior.totalSeconds == e.totalSeconds) {
          continue;
        }
        final op =
            prior?.deepCopy() ??
            DriveEpisodeOp(
              animeSource: row.source,
              animeUrl: row.url,
              url: e.url,
              name: e.name,
              scanlator: e.hasScanlator() ? e.scanlator : null,
              episodeNumber: e.hasEpisodeNumber() ? e.episodeNumber : null,
              sourceOrder: e.sourceOrder,
              dateFetch: e.dateFetch,
              dateUpload: e.dateUpload,
            );
        op
          ..seen = e.seen
          ..bookmark = e.bookmark
          ..fillermark = e.fillermark
          ..lastSecondSeen = e.lastSecondSeen
          ..totalSeconds = e.totalSeconds
          ..updatedAt = _editTime(e.lastModifiedAt, prior?.updatedAt, now);
        out.episodes.add(op);
      }
    }
    _novels.changes(next, out, now);
    _preferences.changes(next, out, now);
    _catalogue.changes(next, out, now);
    _extras.changes(next, out, now);
    if (out == DriveDeltaPacket.getDefault()) return null;
    return out
      ..schemaVersion = 2
      ..deviceId = deviceId
      ..seq = Int64(seq)
      ..createdAt = now
      ..isSnapshot = isSnapshot;
  }
}
