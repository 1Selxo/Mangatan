import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/modules/anime/anime_player_view.dart';
import 'package:mangayomi/router/router.dart';
import 'package:mangayomi/services/external_video.dart';
import 'package:mangayomi/services/get_video_list.dart';

import 'harness/journey.dart';

void main() {
  testWidgets('file launches replace one player and leave a single Back step', (
    tester,
  ) async {
    final opened = <String?>[];
    final journey = await Journey.start(
      tester,
      overrides: [
        // Stop at the player loading screen, before native video initialization.
        getVideoListProvider.overrideWith((ref, episode) {
          opened.add(episode.archivePath);
          return Completer<Never>().future;
        }),
      ],
    );
    final home = journey.router.state.uri;
    Future<void> open(String name) async {
      final video = await realWork(tester, 'opening $name', () async {
        final file = File('${journey.directory.path}/$name')..createSync();
        return (await ExternalVideo.open(
          file.uri,
          platform: Platform.isWindows
              ? TargetPlatform.windows
              : TargetPlatform.linux,
        ))!;
      });
      showExternalVideo(journey.router, video);
      await journey.settle();
      expect(journey.router.state.name, 'openVideo');
      final player = tester.widget<AnimePlayerView>(
        find.byType(AnimePlayerView),
      );
      expect(player.file?.name, name);
      expect(player.episodeId, isNull);
    }

    await open('録画 #1.mp4');
    await open('録画 #1.mp4');
    expect(opened, hasLength(1));
    await open('movie.mkv');
    expect(opened, hasLength(2));
    await journey.back();
    expect(journey.router.state.uri, home);
    expect(find.byType(AnimePlayerView), findsNothing);
    await open('movie.mkv');
    expect(opened, hasLength(3));
    await journey.back();
  });
}
