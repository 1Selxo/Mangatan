import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mangayomi/services/mining/jimaku_service.dart';

void main() {
  test(
    'uses Chimahon exact series title instead of combining stream metadata',
    () {
      final guess = buildChimahonJimakuGuess(
        animeTitle: 'Psycho-Pass',
        mediaTitle: ': Rearing Conventions,',
        videoTitle: ': Rearing Conventions,',
        videoUrl: 'https://stream.example/video/master.m3u8',
        episodeNumber: 1,
      );

      expect(guess.title, 'Psycho-Pass');
      expect(guess.episode, 1);
      expect(guess.displayName, 'Psycho-Pass episode 1');
    },
  );

  test(
    'searches both Chimahon entry categories with the raw API key',
    () async {
      final requests = <http.Request>[];
      final service = JimakuSubtitleService(
        client: MockClient((request) async {
          requests.add(request);
          return http.Response(
            jsonEncode([
              {
                'id': request.url.queryParameters['anime'] == 'true' ? 1 : 2,
                'name': 'Psycho-Pass',
              },
            ]),
            200,
          );
        }),
      );

      final entries = await service.searchEntries(
        apiKey: '  jimaku-key  ',
        query: 'Psycho-Pass',
      );

      expect(entries.map((entry) => entry.id), [1, 2]);
      expect(requests, hasLength(2));
      expect(requests.map((request) => request.url.queryParameters['anime']), [
        'true',
        'false',
      ]);
      expect(
        requests.every(
          (request) => request.url.queryParameters['query'] == 'Psycho-Pass',
        ),
        isTrue,
      );
      expect(
        requests.every(
          (request) => request.headers['Authorization'] == 'jimaku-key',
        ),
        isTrue,
      );
    },
  );

  test('sends the API key only to Jimaku file links', () async {
    final keys = <String, String?>{};
    final client = MockClient((request) async {
      keys[request.url.toString()] = request.headers['Authorization'];
      return http.Response('1\n00:00:01,000 --> 00:00:02,000\nhi\n', 200);
    });
    final directory = await Directory.systemTemp.createTemp('jimaku_key');
    addTearDown(() => directory.delete(recursive: true));
    final service = JimakuSubtitleService(client: client);

    for (final url in [
      'https://jimaku.cc/entry/1/download/a.srt',
      'https://cdn.example.test/b.srt',
      'http://jimaku.cc/c.srt',
    ]) {
      await service.downloadFile(
        apiKey: 'jimaku-key',
        file: JimakuFile(
          url: Uri.parse(url),
          name: Uri.parse(url).pathSegments.last,
          size: 0,
          lastModified: '',
        ),
        outputDirectory: directory,
      );
    }

    expect(keys, {
      'https://jimaku.cc/entry/1/download/a.srt': 'jimaku-key',
      'https://cdn.example.test/b.srt': null,
      'http://jimaku.cc/c.srt': null,
    });
  });

  test('prefers exact title matches over sequels', () {
    const entries = [
      JimakuEntry(id: 1, name: 'Psycho-Pass 2'),
      JimakuEntry(id: 2, name: 'PSYCHO-PASS', englishName: 'Psycho-Pass'),
    ];

    expect(selectJimakuEntries(entries, 'Psycho-Pass').single.id, 2);
  });

  test('matches all exact title aliases and only one fuzzy fallback', () {
    const entries = [
      JimakuEntry(id: 1, name: 'Hana Yori Dango Final'),
      JimakuEntry(id: 2, name: 'Hana Yori Dango', japaneseName: '花より男子'),
      JimakuEntry(
        id: 3,
        name: 'Boys Over Flowers',
        englishName: 'HANA-YORI-DANGO',
        japaneseName: '花より男子',
      ),
    ];
    for (final query in ['hana yori dango', '花より男子']) {
      expect(selectJimakuEntries(entries, query).map((e) => e.id), [2, 3]);
    }
    expect(selectJimakuEntries(entries, 'Hana Yori'), hasLength(1));
    expect(selectJimakuEntries([], 'Hana Yori'), isEmpty);
  });

  test('parses the season in Japanese drama filenames and local videos', () {
    for (final name in ['花より男子１st ＃01 (resynced).srt', '花より男子1st #01.mkv']) {
      final result = guessJimakuMedia(name)!;
      expect((result.title, result.season, result.episode), ('花より男子', 1, 1));
    }
    final guess = buildChimahonJimakuGuess(
      mediaTitle: 'Hana Yori Dango S01E01.mkv',
    );
    expect(
      (guess.title, guess.season, guess.episode),
      ('Hana Yori Dango', 1, 1),
    );
  });

  test('no episode number does not pull down an entire series', () {
    final files = [
      for (final name in ['Show S01E01.srt', 'Show S01E02.srt', 'Show.srt'])
        JimakuFile(url: Uri.file(name), name: name, size: 1, lastModified: ''),
    ];
    const guess = JimakuMediaGuess(title: 'Show');
    expect(
      files.matchedSubtitleFiles(guess, episodeFiltered: false).single.name,
      'Show.srt',
    );
    expect(
      files.matchedSubtitleFiles(guess, episodeFiltered: false, movie: true),
      hasLength(3),
    );
  });

  test('one failed listing or download leaves other matches usable', () async {
    final directory = await Directory.systemTemp.createTemp('jimaku-partial-');
    addTearDown(() => directory.delete(recursive: true));
    final service = JimakuSubtitleService(
      client: MockClient((request) async {
        final path = request.url.path;
        if (path.endsWith('/search')) {
          final anime = request.url.queryParameters['anime'] == 'true';
          return http.Response(
            jsonEncode([
              {'id': anime ? 1 : 2, 'name': 'Show'},
            ]),
            200,
          );
        }
        if (path.endsWith('/1/files') || path.endsWith('broken.srt')) {
          return http.Response('', 503);
        }
        if (path.endsWith('/2/files')) {
          return http.Response(
            jsonEncode([
              for (final version in ['broken', 'working'])
                {
                  'url': 'https://jimaku.cc/$version.srt',
                  'name': 'Show - 01 $version.srt',
                },
            ]),
            200,
          );
        }
        return http.Response('ok', 200);
      }),
    );
    addTearDown(service.close);
    final files = await service.findMatchingFiles(
      apiKey: 'key',
      guess: const JimakuMediaGuess(title: 'Show', episode: 1),
    );
    final downloaded = await service.downloadFiles(
      apiKey: 'key',
      files: files,
      outputDirectory: directory,
    );
    expect(
      downloaded.single.uri.pathSegments.last,
      '[Live action] Show - 01 working.srt',
    );
    expect(await downloaded.single.readAsString(), 'ok');
    await expectLater(
      service.downloadFiles(
        apiKey: 'key',
        files: [files.first],
        outputDirectory: directory,
      ),
      throwsA(isA<JimakuException>()),
    );
  });

  test('matches absolute One Piece episodes in season-numbered SRT files', () {
    const fileName =
        'ワンピース.S03E051.第279話 滝に向かって飛べ！ルフィの想い!!'
        'WEBRip.Amazon.ja-jp.srt';
    final parsed = guessJimakuMedia(fileName);
    final files = [
      JimakuFile(
        url: Uri.parse('https://jimaku.cc/files/one-piece-279.srt'),
        name: fileName,
        size: 32380,
        lastModified: '',
      ),
    ];

    expect(parsed?.episode, 279);
    expect(parsed?.episodeCandidates, containsAll(<int>{51, 279}));
    expect(
      files.matchedSubtitleFiles(
        const JimakuMediaGuess(title: 'One Piece', episode: 51),
        episodeFiltered: false,
      ),
      hasLength(1),
    );
  });

  test('accepts supported text tracks and rejects archives and mismatched episodes', () {
    final files = [
      for (final name in [
        'S01E01.srt',
        'S01E01.ASS',
        'S01E01.sSa',
        'S01E01.vtt',
        'S01E01.ass.zip',
        'S01E01.mkv',
        'S01E01.ass.bak',
        'S01E02.ass',
        'S02E01.ssa',
      ])
        JimakuFile(url: Uri.file(name), name: name, size: 10, lastModified: ''),
    ];

    final matches = files.matchedSubtitleFiles(
      const JimakuMediaGuess(title: 'Show', season: 1, episode: 1),
      episodeFiltered: true,
    );
    expect(
      matches.map((file) => file.name),
      unorderedEquals(['S01E01.srt', 'S01E01.ASS', 'S01E01.sSa', 'S01E01.vtt']),
    );
  });

  test(
    'retries the unfiltered file endpoint exactly when episode files miss',
    () async {
      final requestedEpisodes = <String?>[];
      final service = JimakuSubtitleService(
        client: MockClient((request) async {
          requestedEpisodes.add(request.url.queryParameters['episode']);
          return http.Response(
            jsonEncode(
              request.url.queryParameters.containsKey('episode')
                  ? []
                  : [
                      {
                        'url': 'https://jimaku.cc/files/psycho-pass-1.srt',
                        'name': 'Psycho-Pass Episode 1.srt',
                        'size': 10,
                        'last_modified': '',
                      },
                    ],
            ),
            200,
          );
        }),
      );

      final files = await service.matchingFiles(
        apiKey: 'key',
        entry: const JimakuEntry(id: 7, name: 'Psycho-Pass'),
        guess: const JimakuMediaGuess(title: 'Psycho-Pass', episode: 1),
      );

      expect(requestedEpisodes, ['1', null]);
      expect(files.single.name, 'Psycho-Pass Episode 1.srt');
    },
  );

  test('deduplicates matched files by URL exactly like Chimahon', () async {
    final service = JimakuSubtitleService(
      client: MockClient((request) async {
        return http.Response(
          jsonEncode([
            {
              'url': 'https://jimaku.cc/files/psycho-pass-1.srt',
              'name': 'Psycho-Pass Episode 1.srt',
              'size': 10,
              'last_modified': '',
            },
            {
              'url': 'https://jimaku.cc/files/psycho-pass-1.srt',
              'name': 'Psycho-Pass Episode 1 duplicate.srt',
              'size': 10,
              'last_modified': '',
            },
          ]),
          200,
        );
      }),
    );

    final files = await service.matchingFiles(
      apiKey: 'key',
      entry: const JimakuEntry(id: 7, name: 'Psycho-Pass'),
      guess: const JimakuMediaGuess(title: 'Psycho-Pass', episode: 1),
    );

    expect(files, hasLength(1));
  });

  test('downloads matching subtitles with their original extensions', () async {
    final requested = <String>[];
    final service = JimakuSubtitleService(
      client: MockClient((request) async {
        requested.add(request.url.pathSegments.last);
        return http.Response('subtitle:${request.url.pathSegments.last}', 200);
      }),
    );
    final directory = await Directory.systemTemp.createTemp('jimaku-many-');
    addTearDown(() => directory.delete(recursive: true));
    final files = [
      JimakuFile(
        url: Uri.parse('https://jimaku.cc/files/episode-a.srt'),
        name: 'episode-a.srt',
        size: 10,
        lastModified: '',
      ),
      JimakuFile(
        url: Uri.parse('https://jimaku.cc/files/episode-b.ass'),
        name: 'episode-b.ass',
        size: 20,
        lastModified: '',
      ),
    ];

    final downloaded = await service.downloadFiles(
      apiKey: 'token',
      files: files,
      outputDirectory: directory,
    );

    expect(requested, ['episode-a.srt', 'episode-b.ass']);
    expect(await downloaded[0].readAsString(), 'subtitle:episode-a.srt');
    expect(await downloaded[1].readAsString(), 'subtitle:episode-b.ass');
  });
}
