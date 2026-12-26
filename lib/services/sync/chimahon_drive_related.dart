part of 'chimahon_drive_packets.dart';

class _DriveRelated {
  final _history = <_Child, DriveHistoryOp>{};
  final _tracks = <(_Entry, Int64), DriveTrackOp>{};
  final _excluded = <_Entry, DriveExcludedScanlatorsOp>{};

  void add(
    Iterable<DriveHistoryOp> history,
    Iterable<DriveTrackOp> tracks,
    Iterable<DriveExcludedScanlatorsOp> excluded,
  ) {
    for (final h in history) {
      final key = ((h.parentSource, h.parentUrl), h.itemUrl);
      final old = _history[key];
      // A zero lastRead is a reset at updatedAt. A later reread supersedes
      // that reset. In both cases accumulated time is monotonic.
      final clock = h.lastRead > 0 ? h.lastRead : h.updatedAt;
      final prior = old == null
          ? Int64.ZERO
          : old.lastRead > 0
          ? old.lastRead
          : old.updatedAt;
      final winner = old == null || clock >= prior ? h : old;
      final time = old == null || h.timeRead > old.timeRead
          ? h.timeRead
          : old.timeRead;
      _history[key] = time == winner.timeRead
          ? winner
          : (winner.deepCopy()..timeRead = time);
    }
    for (final row in tracks) {
      _latest(
        _tracks,
        ((row.parentSource, row.parentUrl), row.syncId),
        row,
        (v) => v.updatedAt,
      );
    }
    for (final row in excluded) {
      _latest(_excluded, (row.source, row.url), row, (v) => v.updatedAt);
    }
  }

  BackupTracking _track(DriveTrackOp t) => BackupTracking(
    syncId: t.syncId.toInt(),
    mediaId: t.remoteId,
    libraryId: t.hasLibraryId() ? t.libraryId : null,
    title: t.title,
    lastChapterRead: t.lastProgress,
    totalChapters: t.totalItems.toInt(),
    status: t.status.toInt(),
    score: t.score,
    trackingUrl: t.remoteUrl,
    startedReadingDate: t.startDate,
    finishedReadingDate: t.finishDate,
    private: t.privateTrack,
  );

  void project(
    List<BackupHistory>? Function(_Entry) history,
    List<BackupTracking>? Function(_Entry) tracks,
    List<String>? Function(_Entry) excluded,
  ) {
    for (final row in _history.values) {
      history((row.parentSource, row.parentUrl))?.add(
        BackupHistory(
          url: row.itemUrl,
          lastRead: row.lastRead,
          readDuration: row.timeRead,
        ),
      );
    }
    for (final row in _tracks.values) {
      if (!row.deleted) {
        tracks((row.parentSource, row.parentUrl))?.add(_track(row));
      }
    }
    for (final row in _excluded.values) {
      excluded((row.source, row.url))?.addAll(row.scanlators);
    }
  }

  void changes(
    _Entry key,
    Iterable<BackupHistory> history,
    Iterable<BackupTracking> tracks,
    List<DriveHistoryOp> historyOut,
    List<DriveTrackOp> trackOut,
    Int64 now,
  ) {
    for (final h in history) {
      final old = _history[(key, h.url)];
      if (old != null) {
        if (old.lastRead == Int64.ZERO && h.lastRead <= old.updatedAt) continue;
        if (h.lastRead <= old.lastRead && h.readDuration <= old.timeRead) {
          continue;
        }
      }
      if (h.lastRead <= 0) continue;
      historyOut.add(
        DriveHistoryOp(
          parentSource: key.$1,
          parentUrl: key.$2,
          itemUrl: h.url,
          lastRead: old != null && old.lastRead > h.lastRead
              ? old.lastRead
              : h.lastRead,
          timeRead: old != null && old.timeRead > h.readDuration
              ? old.timeRead
              : h.readDuration,
          updatedAt: now,
        ),
      );
    }
    for (final t in tracks) {
      final id = Int64(t.syncId);
      final old = _tracks[(key, id)];
      if (old != null) {
        // The local envelope has no per-tracker edit clock. A remote deletion
        // must never be undone by a stale cached row.
        if (old.deleted) continue;
        // The old protobuf uses floats for progress and score, Drive doubles.
        // Compare at the projected precision and leave richer values intact.
        if (const ListEquality<int>().equals(
          _track(old).writeToBuffer(),
          t.writeToBuffer(),
        )) {
          continue;
        }
      }
      final row =
          old?.deepCopy() ??
          DriveTrackOp(parentSource: key.$1, parentUrl: key.$2, syncId: id);
      row
        ..remoteId = t.hasMediaId() ? t.mediaId : Int64(t.mediaIdInt)
        ..title = t.title
        ..lastProgress = t.lastChapterRead
        ..totalItems = Int64(t.totalChapters)
        ..status = Int64(t.status)
        ..score = t.score
        ..remoteUrl = t.trackingUrl
        ..startDate = t.startedReadingDate
        ..finishDate = t.finishedReadingDate
        ..privateTrack = t.private
        ..updatedAt = now;
      if (t.hasLibraryId()) row.libraryId = t.libraryId;
      trackOut.add(row);
    }
  }
}
