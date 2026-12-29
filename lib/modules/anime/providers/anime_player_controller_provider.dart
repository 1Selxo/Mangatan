import 'package:flutter_riverpod/misc.dart';
import 'package:mangayomi/repositories/settings_repository.dart';
import 'package:mangayomi/repositories/track_repository.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/modules/anime/utils/playback_progress.dart';
import 'package:mangayomi/modules/reader_common/mixins/chapter_controller_mixin.dart';
import 'package:mangayomi/utils/extensions/chapter_extensions.dart';
import 'package:mangayomi/modules/more/settings/player/providers/player_state_provider.dart';
import 'package:mangayomi/services/aniskip.dart';
import 'package:mangayomi/utils/chapter_recognition.dart';
import 'package:mangayomi/utils/riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:mangayomi/main.dart';
import 'package:mangayomi/repositories/chapter_repository.dart';
part 'anime_player_controller_provider.g.dart';

final fullscreenProvider = StateProvider<bool>(() => false);

@riverpod
class AnimeStreamController extends _$AnimeStreamController
    with ChapterControllerMixin {
  @override
  KeepAliveLink build({required Chapter episode}) {
    // A file opened from the system has no database row or adjacent episodes.
    if (episode.id != null) {
      _sessionEpisode = chapterRepository.resolveForReading(episode);
      ref.onDispose(chapterRepository.retainForReading(this.episode));
    }
    _keepAliveLink = ref.keepAlive();
    return _keepAliveLink!;
  }

  Chapter? _sessionEpisode;
  @override
  Chapter get episode => _sessionEpisode ?? super.episode;

  KeepAliveLink? _keepAliveLink;
  KeepAliveLink? get keepAliveLink => _keepAliveLink;

  // Bridge the mixin's `chapter` contract to the `episode` build parameter.
  @override
  Chapter get chapter => episode;

  // Keep incognitoMode as a final field (read once, not on every access).
  @override
  late final bool incognitoMode =
      episode.id == null || settingsRepository.current.incognitoMode!;

  // ---------------------------------------------------------------------------
  // Anime-flavoured aliases (preserve the existing public API)
  // ---------------------------------------------------------------------------

  (int, bool) getEpisodeIndex() => getChapterIndex();

  Chapter getPrevEpisode() => getPrevChapter();
  Chapter getNextEpisode() => getNextChapter();

  bool get hasPreviousEpisode => episode.id != null && hasPreviousChapter;
  bool get hasNextEpisode => episode.id != null && hasNextChapter;

  int getEpisodesLength(bool isInFilterList) =>
      getChaptersLength(isInFilterList);

  // ---------------------------------------------------------------------------
  // Playback position
  // ---------------------------------------------------------------------------

  Duration getCurrentPosition() {
    if (incognitoMode || episode.isRead == true) return Duration.zero;
    return storedPlaybackTime(episode.lastPageRead);
  }

  /// A queued progress update may run after an import or a more recent
  /// completion. Only edit the playback fields on a still-existing episode.
  Future<void> setCurrentPosition(
    Duration duration,
    Duration? totalDuration, {
    bool save = false,
    bool completed = false,
  }) async {
    if (incognitoMode || episode.isRead == true || duration.isNegative) return;
    final ep = episode;
    final id = ep.id;
    if (id == null) return;
    final seen =
        completed ||
        reachedPlaybackThreshold(
          duration,
          totalDuration,
          ref.read(markEpisodeAsSeenTypeStateProvider),
        );
    if (!seen && !save) return;
    final session = ref;
    final saved = await chapterRepository.writeTransactionAsync(() async {
      final stored = await isar.chapters.get(id);
      if (stored == null ||
          stored.mangaId != ep.mangaId ||
          stored.isRead == true) {
        return null;
      }
      stored.isRead = seen;
      stored.lastPageRead = duration.inMilliseconds.toString();
      if (totalDuration != null && totalDuration > Duration.zero) {
        stored.duration = totalDuration.inMilliseconds.toString();
      }
      stored.updatedAt = DateTime.now().millisecondsSinceEpoch;
      await isar.chapters.put(stored);
      return stored;
    });
    if (saved == null) return;
    ep
      ..isRead = saved.isRead
      ..lastPageRead = saved.lastPageRead
      ..duration = saved.duration
      ..updatedAt = saved.updatedAt;
    if (seen && session.mounted && ep.manga.value != null) {
      ep.updateTrackChapterRead(session);
    }
  }

  /// Persists the terminal playback state before the player route is replaced.
  ///
  /// Some backends emit `completed` before their final position event. Using
  /// the known total duration here makes completion deterministic and awaiting
  /// the history write keeps route disposal from racing it.
  Future<void> completeEpisode(
    Duration totalDuration, {
    int elapsedSeconds = 0,
    Duration? lastPosition,
  }) async {
    if (incognitoMode) return;
    final total = totalDuration > Duration.zero
        ? totalDuration
        : storedPlaybackTime(episode.duration);
    final completedPosition = total > Duration.zero
        ? total
        : lastPosition != null && lastPosition > Duration.zero
        ? lastPosition
        : storedPlaybackTime(episode.lastPageRead);
    await setCurrentPosition(completedPosition, total, completed: true);
    await setHistoryUpdate(elapsedSeconds: elapsedSeconds);
  }

  // ---------------------------------------------------------------------------
  // AniSkip
  // ---------------------------------------------------------------------------

  (int, int)? _getTrackId() {
    final malId = trackRepository.getMediaIdBySyncAndManga(
      1,
      episode.manga.value!.id!,
    );
    final aniId = trackRepository.getMediaIdBySyncAndManga(
      2,
      episode.manga.value!.id!,
    );
    return switch (malId) {
      != null => (malId, 1),
      == null => switch (aniId) {
        != null => (aniId, 2),
        _ => null,
      },
      _ => null,
    };
  }

  Future<List<Results>?> getAniSkipResults(
    Function(List<Results>) result,
  ) async {
    if (episode.id == null) return null;
    await Future.delayed(const Duration(milliseconds: 300));
    final id = _getTrackId();
    if (id != null) {
      final res = await ref
          .read(aniSkipProvider.notifier)
          .getResult(
            id,
            ChapterRecognition().parseEpisodeNumber(
              episode.manga.value!.name!,
              episode.name!,
            ),
            0,
          );
      result.call(res ?? []);
      return res;
    }
    return null;
  }
}
