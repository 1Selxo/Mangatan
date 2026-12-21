import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mangayomi/services/download_manager/jimaku_download.dart';
import 'package:mangayomi/services/mining/jimaku_service.dart';

void main() {
  test(
    'saves only matching episode subtitles to persistent offline sidecars',
    () async {
      final dir = await Directory.systemTemp.createTemp('jimaku-offline-test-');
      final service = JimakuSubtitleService(
        client: MockClient((request) async {
          if (request.url.path.endsWith('/search')) {
            expect(request.url.queryParameters['query'], 'One Piece');
            return http.Response(
              jsonEncode([
                {'id': 1, 'name': 'One Piece'},
              ]),
              200,
            );
          }
          if (request.url.path.endsWith('/files')) {
            expect(request.url.queryParameters['episode'], '316');
            return http.Response(
              jsonEncode([
                {
                  'url': 'https://example.com/316.srt',
                  'name': 'One Piece - 316.srt',
                },
                {
                  'url': 'https://example.com/317.srt',
                  'name': 'One Piece - 317.srt',
                },
              ]),
              200,
            );
          }
          expect(request.url.path, '/316.srt');
          return http.Response(
            '1\n00:00:01,000 --> 00:00:02,000\nHello\n',
            200,
          );
        }),
      );
      try {
        final files = await downloadJimakuSidecars(
          service: service,
          apiKey: 'test',
          guess: const JimakuMediaGuess(title: 'One Piece', episode: 316),
          chapterDirectory: '${dir.path}/episode316',
        );
        expect(files, hasLength(1));
        expect(
          files.single.parent.path,
          Directory('${dir.path}/episode316_subtitles').path,
        );
        expect(await files.single.readAsString(), contains('Hello'));
      } finally {
        service.close();
        await dir.delete(recursive: true);
      }
    },
  );
  test(
    'downloads episode variants from both adaptations without collisions',
    () async {
      final dir = await Directory.systemTemp.createTemp('jimaku-both-');
      addTearDown(() => dir.delete(recursive: true));
      final requested = <String>[];
      final service = JimakuSubtitleService(
        client: MockClient((request) async {
          final path = request.url.path;
          final query = request.url.queryParameters;
          http.Response json(Object data) => http.Response.bytes(
            utf8.encode(jsonEncode(data)),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
          if (path.endsWith('/search')) {
            return json([
              {
                'id': query['anime'] == 'true' ? 1404 : 4907,
                'name': 'Hana Yori Dango',
              },
              {'id': 7816, 'name': 'Hana Yori Dango Final'},
            ]);
          }
          if (path.endsWith('/files')) {
            requested.add('$path?${query['episode']}');
            if (path.endsWith('/1404/files')) {
              return json([
                {'name': 'S01E01.srt', 'url': 'https://jimaku.cc/anime.srt'},
              ]);
            }
            // Only this entry needs the unfiltered retry.
            if (query.containsKey('episode')) return json([]);
            return json([
              {'name': 'S01E01.srt', 'url': 'https://jimaku.cc/drama.srt'},
              {'name': 'S01E01.ASS', 'url': 'https://jimaku.cc/first.ass'},
              {'name': 'S01E01.ASS', 'url': 'https://jimaku.cc/second.ass'},
              {'name': 'S01E01.zip', 'url': 'https://jimaku.cc/pack.zip'},
              {
                'name': '花より男子１st ＃01 (resynced).srt',
                'url': 'https://jimaku.cc/resync.srt',
              },
              {
                'name': '花より男子２nd ＃01.srt',
                'url': 'https://jimaku.cc/wrong-season.srt',
              },
              {
                'name': 'S01E02.srt',
                'url': 'https://jimaku.cc/wrong-episode.srt',
              },
              {'name': 'S01E01 copy.srt', 'url': 'https://jimaku.cc/anime.srt'},
            ]);
          }
          return http.Response(path, 200);
        }),
      );
      addTearDown(service.close);
      final files = await downloadJimakuSidecars(
        service: service,
        apiKey: 'key',
        guess: const JimakuMediaGuess(
          title: 'Hana Yori Dango',
          episode: 1,
          season: 1,
        ),
        chapterDirectory: '${dir.path}/episode',
      );
      expect(requested, [
        '/api/entries/1404/files?1',
        '/api/entries/4907/files?1',
        '/api/entries/4907/files?null',
      ]);
      expect(
        {
          for (final file in files)
            file.uri.pathSegments.last: await file.readAsString(),
        },
        {
          '[Anime] S01E01.srt': '/anime.srt',
          '[Live action] S01E01.srt': '/drama.srt',
          '[Live action] S01E01.ASS': '/first.ass',
          '[Live action] S01E01 (2).ASS': '/second.ass',
          '[Live action] 花より男子１st ＃01 (resynced).srt': '/resync.srt',
        },
      );
    },
  );
  test('missing API key does not make requests', () async {
    final service = JimakuSubtitleService(
      client: MockClient((_) async => throw StateError('Unexpected request')),
    );
    try {
      expect(
        await downloadJimakuSidecars(
          service: service,
          apiKey: '',
          guess: const JimakuMediaGuess(title: 'One Piece', episode: 1),
          chapterDirectory: 'unused',
        ),
        isEmpty,
      );
    } finally {
      service.close();
    }
  });
}
