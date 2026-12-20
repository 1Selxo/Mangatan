import 'dart:async';
import 'dart:io';

import 'package:mangayomi/repositories/download_repository.dart';

import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/video.dart';
import 'package:mangayomi/services/local_folders.dart';
import 'package:mangayomi/repositories/settings_repository.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/services/downloaded_chapter.dart';
import 'package:mangayomi/services/http/m_client.dart';
import 'package:mangayomi/services/isolate_service.dart';
import 'package:mangayomi/services/m_extension_server.dart';
import 'package:mangayomi/services/torrent_server.dart';
import 'package:mangayomi/services/youtube/youtube_service.dart';
import 'package:mangayomi/utils/utils.dart';
import 'package:mangayomi/utils/extensions/string_extensions.dart';
import 'package:mangayomi/services/perf/perf_metrics.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:path/path.dart' as p;

import '../models/source.dart';

import 'package:mangayomi/utils/error_toast.dart';
part 'get_video_list.g.dart';

typedef ResolvedStreams = (List<Video>, bool, List<String>, Directory?);
({String key, ResolvedStreams data, DateTime expires})? _prepared;

Timer? _expiration;

String _episodeKey(Chapter episode) =>
    '${episode.mangaId}/${episode.id}/${episode.url}';

/// Keep only one successful remote resolution, briefly, across route
/// replacement. A freshly loaded Chapter object has different identity.
Future<void> prepareNextStream(
  Chapter episode,
  Future<ResolvedStreams> request,
) async {
  try {
    final data = await request;
    if (!data.$2 && data.$3.isEmpty && data.$1.isNotEmpty) {
      _expiration?.cancel();
      _expiration = Timer(const Duration(seconds: 90), () {
        _prepared = null;
      });
      _prepared = (
        key: _episodeKey(episode),
        data: data,
        expires: DateTime.now().add(const Duration(seconds: 90)),
      );
    }
  } catch (_) {
    /* The normal episode open retries and handles errors. */
  }
}

@riverpod
Future<(List<Video>, bool, List<String>, Directory?)> getVideoList(
  Ref ref, {
  required Chapter episode,
}) => PerfMetrics.trace(PerfFlow.openEpisode, () async {
  final prepared = _prepared;
  if (prepared != null &&
      (prepared.key == _episodeKey(episode) ||
          prepared.expires.isBefore(DateTime.now()))) {
    _expiration?.cancel();
    _prepared = null;
    if (prepared.expires.isAfter(DateTime.now())) return prepared.data;
  }
  (List<Video>, bool, List<String>, Directory?) result;
  final keepAlive = ref.keepAlive();
  try {
    final storageProvider = StorageProvider();
    // Only touch the (public) mpv config dir when the mpv-config feature is on.
    // Otherwise a fresh install with no all-files access would hit a permission
    // error just for streaming an episode — the dir was being created on every
    // play even though useMpvConfig defaults to false. See #740.
    final useMpvConfig =
        settingsRepository.currentOrNull?.useMpvConfig ?? false;
    final mpvDirectory = useMpvConfig
        ? await storageProvider.getMpvDirectory()
        : null;
    if (episode.id == null && episode.archivePath?.isNotEmpty == true) {
      // Open an OS-supplied document directly. It has no downloads folder,
      // and an Android content URI must reach media_kit unchanged.
      final resource = episode.archivePath!;
      keepAlive.close();
      return (
        [Video(resource, episode.name!, resource)],
        true,
        const <String>[],
        mpvDirectory,
      );
    }
    if (episode.manga.value?.source == youtubeSourceName) {
      final videos = await YouTubeService.resolveVideoStreams(episode.url!);
      keepAlive.close();
      return (videos, false, const <String>[], mpvDirectory);
    }
    final isLocalArchive =
        episode.manga.value!.isLocalArchive! &&
        episode.manga.value!.source != "torrent";
    // Episodes downloaded on the builds that sent downloads to a local folder
    // are still in that folder, so look there as well as in the downloads
    // directory rather than only where new downloads land.
    final episodeFileName =
        "${episode.name!.replaceForbiddenCharacters(' ')}.mp4";
    final candidateDirectories = await downloadedMangaDirectories(episode);
    final downloadedDirectory = candidateDirectories.firstWhere(
      (directory) => File(p.join(directory.path, episodeFileName)).existsSync(),
      orElse: () => candidateDirectories.first,
    );
    final mp4animePath = p.join(downloadedDirectory.path, episodeFileName);
    final resolvedArchivePath = episode.archivePath?.isNotEmpty ?? false
        ? await resolveLocalArchivePath(episode.archivePath!)
        : null;
    List<String> infoHashes = [];
    // A partial file from a failed download is not a playable local source.
    final incomplete =
        downloadRepository.getByChapterId(episode.id)?.isDownload == false;
    if ((!incomplete && await File(mp4animePath).exists()) || isLocalArchive) {
      final animeDir =
          episode.archivePath != null && episode.manga.value?.source == "local"
          ? Directory(p.dirname(episode.archivePath!))
          : null;
      final chapterDirectory = (await storageProvider.getMangaChapterDirectory(
        episode,
        mangaMainDirectory: animeDir ?? downloadedDirectory,
      ))!;
      final path = isLocalArchive ? resolvedArchivePath : mp4animePath;
      final subtitlesDir = Directory(
        p.join('${chapterDirectory.path}_subtitles'),
      );
      List<Track> subtitles = [];
      if (subtitlesDir.existsSync()) {
        for (var element in subtitlesDir.listSync()) {
          if (element is File) {
            final subtitle = Track(
              label: element.uri.pathSegments.last.replaceAll('.srt', ''),
              file: element.uri.toString(),
            );
            subtitles.add(subtitle);
          }
        }
      }
      keepAlive.close();
      return (
        [Video(path!, episode.name!, path, subtitles: subtitles)],
        true,
        infoHashes,
        mpvDirectory,
      );
    }
    final source = getSource(
      episode.manga.value!.lang!,
      episode.manga.value!.source!,
      episode.manga.value!.sourceId,
      installedOnly: true,
    );
    final proxyServer = await prepareMihonBridge(ref, source);

    final isMihonTorrent =
        source?.sourceCodeLanguage == SourceCodeLanguage.mihon &&
        source!.name!.contains("(Torrent");
    if ((source?.isTorrent ?? false) ||
        episode.manga.value!.source == "torrent" ||
        isMihonTorrent) {
      List<Video> list = [];

      List<Video> torrentList = [];
      if (episode.archivePath?.isNotEmpty ?? false) {
        final (videos, infohash) = await MTorrentServer().getTorrentPlaylist(
          episode.url,
          episode.archivePath,
        );
        keepAlive.close();
        final hashes = <String>{};
        if (infohash != null && infohash.isNotEmpty) {
          hashes.add(infohash);
        }
        for (var video in videos) {
          final h = Uri.tryParse(video.url)?.queryParameters['infohash'];
          if (h != null && h.isNotEmpty) {
            hashes.add(h);
          }
        }
        return (videos, false, hashes.toList(), mpvDirectory);
      }

      try {
        list = await getIsolateService.get<List<Video>>(
          url: episode.url!,
          source: source,
          serviceType: 'getVideoList',
          proxyServer: proxyServer,
        );
      } catch (e, stackTrace) {
        recordError(e, stack: stackTrace, source: 'get_video_list');
        list = [Video(episode.url!, episode.name!, episode.url!)];
      }

      for (var v in list) {
        final (videos, infohash) = await MTorrentServer().getTorrentPlaylist(
          v.url,
          episode.archivePath,
        );
        if (infohash != null &&
            infohash.isNotEmpty &&
            !infoHashes.contains(infohash)) {
          infoHashes.add(infohash);
        }
        for (var video in videos) {
          torrentList.add(
            video..quality = video.quality.substringBeforeLast("."),
          );
          final videoHash = Uri.tryParse(video.url)
              ?.queryParameters['infohash'];
          if (videoHash != null &&
              videoHash.isNotEmpty &&
              !infoHashes.contains(videoHash)) {
            infoHashes.add(videoHash);
          }
        }
      }
      keepAlive.close();
      return (torrentList, false, infoHashes, mpvDirectory);
    }

    // Some sources probe several hosts and keep the ones that succeed. Wait
    // for that aggregate result before asking the user to solve one failed
    // host's Cloudflare challenge.
    final cloudflareAlerts = CloudflareAlertScope();
    final videos = await cloudflareAlerts.run(() async {
      final list = await getIsolateService.get<List<Video>>(
        url: episode.url!,
        source: source,
        serviceType: 'getVideoList',
        proxyServer: proxyServer,
      );
      final videos = <Video>[];
      final qualityCounts = <String, int>{};
      for (final video in list) {
        if (video.url.isEmpty) continue;
        if (videos.any(
          (element) =>
              element.url == video.url && element.quality == video.quality,
        )) {
          continue;
        }
        final baseQuality = video.quality.isEmpty ? 'Default' : video.quality;
        final count = (qualityCounts[baseQuality] ?? 0) + 1;
        qualityCounts[baseQuality] = count;
        video.quality = count > 1 ? '$baseQuality ($count)' : baseQuality;
        videos.add(video);
      }
      return videos;
    }, hasUsableResult: (videos) => videos.isNotEmpty);

    result = (videos, false, infoHashes, mpvDirectory);

    keepAlive.close();
    return result;
  } catch (e) {
    keepAlive.close();
    rethrow;
  }
}, watchFrames: true);
