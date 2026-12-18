import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/video.dart';
import 'package:mangayomi/modules/anime/utils/video_stream_preference.dart';
import 'package:mangayomi/modules/anime/widgets/subtitle_cue_list.dart';
import 'package:mangayomi/modules/manga/reader/mixins/reader_prefetch_mixin.dart';
import 'package:mangayomi/modules/manga/reader/widgets/series_controls.dart';
import 'package:mangayomi/modules/more/activity_screen.dart';
import 'package:mangayomi/modules/more/data_and_storage/providers/backup_decoder.dart';
import 'package:mangayomi/modules/novel/utils/novel_notebook.dart';
import 'package:mangayomi/modules/novel/utils/novel_text.dart';
import 'package:mangayomi/modules/novel/widgets/novel_book_tools.dart';
import 'package:mangayomi/modules/widgets/error_state.dart';
import 'package:mangayomi/services/download_manager/download_limits.dart';
import 'package:mangayomi/services/download_manager/novel_images.dart';
import 'package:mangayomi/services/reading_profiles.dart';

// Widget tests use a virtual clock. Exercise disk persistence separately
// so the widget clock cannot strand an outstanding Hive file write.
class _WidgetProfile extends ReadingProfile {
  _WidgetProfile() : super('manga.10');
  final values = <String, Object?>{};
  @override
  T get<T>(String key, T fallback) =>
      values[key] is T ? values[key] as T : fallback;
  @override
  Future<void> set(String key, Object? value) async {
    values[key] = value;
  }
}

void main() {
  final a = Video('one', 'Host - Sub - 1080p 4.5 Mbps', '');
  final b = Video('two', 'Host - Sub - 720p 2800 kbps', '');
  final c = Video('three', 'Mirror - Sub - 720p 2.1 Mbit/s', '');
  test('choose closest resolution under the bandwidth limit, fall back to smallest', () {
    expect(chooseStream([a, b, c], height: 1080, limit: 3000), b);
    expect(chooseStream([a, b, c], height: 1080, limit: 1500), c);
    expect(chooseStream([a, b], height: 820), b);
    expect(streamBitrateKbps('1080p'), isNull);
  });
  test('recovery switches hosts before quality and exhausts each URL once', () {
    final recovery = StreamRecovery();
    final all = [a, b, c, Video('one', 'Other - 480p', '')];
    expect(recovery.next(all, a), c);
    expect(recovery.next(all, c), b);
    expect(recovery.next(all, b), isNull);
    recovery.reset();
    expect(recovery.next(all, c), b);
    expect(recoverableStreamError('Network read error'), isTrue);
    expect(recoverableStreamError('Failed to load subtitle'), isFalse);
  });
  test(
    'a long final image is incomplete until its end enters the viewport',
    () {
      expect(pageEndVisible(8400, 300, 600), isFalse);
      expect(pageEndVisible(8400, 7800, 600), isTrue);
      expect(pageEndVisible(double.nan, 7800, 600), isFalse);
    },
  );
  test('preload honors off, network and memory pressure', () {
    expect(adaptivePreload(0, memoryPressure: true), 0);
    expect(adaptivePreload(8, memoryPressure: true), 1);
    expect(adaptivePreload(8, memoryPressure: false, throughput: 80), 1);
    expect(adaptivePreload(8, memoryPressure: false, throughput: 400), 3);
    expect(adaptivePreload(8, memoryPressure: false, throughput: 1000), 8);
  });
  test('layout detection avoids mistaking a single cover for a long strip', () {
    expect(suggestedLayout([], [3, 1.3]), isNull);
    expect(suggestedLayout(['Manga'], [3, 2.8]), ReaderMode.webtoon);
    expect(suggestedLayout(['Manga'], []), ReaderMode.rtl);
    expect(suggestedLayout(['Manhua'], []), ReaderMode.ltr);
  });
  group('series choices', () {
    late Directory dir;
    setUpAll(() async {
      dir = await Directory.systemTemp.createTemp('book-profiles');
      Hive.init(dir.path);
      await ReadingProfile.initialize();
    });
    tearDownAll(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });
    test('notebook edits survive reopen and preserve inline markup', () async {
      const source = '<p>  ab<b>cd</b>ef gh</p>';
      final notebook = NovelNotebook(ReadingProfile.series('novel', 1));
      final doc = NovelText(source);
      final mark = NovelNote(
        1,
        'First',
        doc.find('bcde').single,
        'bcde',
        'My note',
        0,
      );
      await notebook.update(mark);
      await notebook.update(
        NovelNote(1, 'First', doc.find('gh').single, 'gh', '', 1),
      );
      await Hive.close();
      await ReadingProfile.initialize();
      expect(notebook.entries.first.note, 'My note');
      await ReadingProfile.series('manga', 10).set('useZones', true);
      expect(
        ReadingProfile.series('manga', 11).get('useZones', false),
        isFalse,
      );
      expect(NovelNotebook(ReadingProfile.series('novel', 2)).entries, isEmpty);
      final annotated = html.parse(notebook.annotate(source, 1));
      expect(annotated.body!.text.trim(), 'abcdef gh');
      expect(annotated.querySelector('b span')!.text, 'cd');
      expect(annotated.querySelectorAll('span').length, 4);
      expect(mark.locate(NovelText('<p>intro</p>$source'))?.paragraph, 1);
      expect(mark.locate(NovelText('<p>bcde bcde</p>')), isNull);
      await notebook.update(mark, remove: true);
      expect(notebook.entries.single.quote, 'gh');
    });
    testWidgets('edit a single tap zone without changing a different series', (
      tester,
    ) async {
      final profile = _WidgetProfile();
      await profile.set('useZones', true);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SeriesControls(profile: profile)),
        ),
      );
      final cell = find.text('Previous').first;
      await tester.ensureVisible(cell);
      await tester.pumpAndSettle();
      await tester.tap(cell);
      await tester.pumpAndSettle();
      expect(profile.get('zones', ''), '112012012');
      expect(
        ReadingProfile.series('manga', 11).get('zones', defaultZones),
        defaultZones,
      );
    });
  });
  test('speech maps edited pronunciation to original UTF-16 indexes', () {
    final spoken = SpokenText.replace(
      'Dr Li 👋',
      'Dr=Doctor\nDr Li=Doctor Lee',
    );
    expect(spoken.value, 'Doctor Lee 👋');
    expect(spoken.original(10), 5);
    expect(spoken.original(100), 'Dr Li 👋'.length);
    expect(isDialogue('  「Hello」'), isTrue);
    expect(isDialogue('Narration.'), isFalse);
  });
  test(
    'timed transcript matches repeated words sequentially and skips gaps',
    () {
      final cues = ['Hello', 'world', 'interlude', 'hello']
          .map(
            (text) => AnimeSubtitleCue(
              index: 0,
              text: text,
              start: Duration.zero,
              end: const Duration(seconds: 1),
            ),
          )
          .toList();
      expect(alignCueParagraphs(['Hello, world!', 'HELLO'], cues), {
        0: 0,
        1: 0,
        3: 1,
      });
    },
  );
  test(
    'download embeds images once and removes credentials off-origin',
    () async {
      final requests = <http.Request>[];
      final result = await offlineNovelImages(
        jsonEncode(
          '<p>Book</p><img data-src="a.png"><img src="a.png"><img src="https://cdn.test/b.jpg"><img src="/bad">',
        ),
        base: 'https://book.test',
        chapter: '/c/1',
        headers: {
          'Cookie': 'abc',
          'Authorization': 'secret',
          'User-Agent': 'reader',
        },
        client: MockClient((request) async {
          requests.add(request);
          if (request.url.path == '/bad') return http.Response('bad', 404);
          return http.Response.bytes(
            [1, 2, 3],
            200,
            headers: {'content-type': 'image/png'},
          );
        }),
      );
      expect(result.missing, 1);
      expect(requests.length, 3);
      expect(requests.first.url.toString(), 'https://book.test/c/a.png');
      expect(requests.first.headers['Cookie'], 'abc');
      expect(requests[1].headers.containsKey('Cookie'), isFalse);
      expect(requests[1].headers.containsKey('Authorization'), isFalse);
      final doc = html.parse(jsonDecode(result.html) as String);
      expect(doc.querySelectorAll('img[src^="data:"]').length, 3);
      expect(doc.querySelectorAll('img').last.attributes['src'], '/bad');
      expect(doc.body!.text, 'Book');
    },
  );
  test(
    'a redirect to a different host drops source-only image headers',
    () async {
      final requests = <http.Request>[];
      final result = await offlineNovelImages(
        '<img src="/one">',
        base: 'https://reader.test',
        chapter: '/book',
        headers: {'X-Private': 'secret'},
        client: MockClient((req) async {
          requests.add(req);
          if (requests.length == 1) {
            return http.Response(
              '',
              302,
              headers: {'location': 'https://cdn.test/one'},
            );
          }
          return http.Response.bytes(
            [1],
            200,
            headers: {'content-type': 'image/jpeg'},
          );
        }),
      );
      expect(result.missing, 0);
      expect(requests.first.headers['X-Private'], 'secret');
      expect(requests.last.headers.containsKey('X-Private'), isFalse);
    },
  );
  test('schedule supports midnight and excludes its end', () {
    expect(inDownloadWindow(60, 1200, 300), isTrue);
    expect(inDownloadWindow(300, 1200, 300), isFalse);
    expect(inDownloadWindow(1380, 1200, 300), isTrue);
    expect(inDownloadWindow(400, 340, 450), isTrue);
    expect(inDownloadWindow(30, 60, 60), isTrue);
  });
  test(
    'partial backups are valid and corrupt sections fail before restore',
    () {
      verifyBackupSections({
        'version': '2',
        'chapters': [<String, dynamic>{}],
      });
      expect(
        () => verifyBackupSections({
          'version': '2',
          'chapters': [false],
        }),
        throwsA(isA<BackupIntegrityError>()),
      );
      expect(
        () => verifyBackupSections({'version': '1'}),
        throwsFormatException,
      );
      expect(
        isBackupPasswordError(
          const BackupIntegrityError('damaged'),
          triedPassword: true,
        ),
        isFalse,
      );
    },
  );
  test('resume estimates understand pages, fractions, and milliseconds', () {
    final chapter = Chapter(mangaId: 1, name: 'A', lastPageRead: '6');
    expect(estimateRemaining(ItemType.manga, chapter, total: 16).minutes, 5);
    chapter.lastPageRead = '0.25';
    expect(estimateRemaining(ItemType.novel, chapter, total: 12).minutes, 9);
    chapter.lastPageRead = '120000';
    expect(
      estimateRemaining(ItemType.anime, chapter, total: 420000).minutes,
      5,
    );
    expect(
      estimateRemaining(ItemType.manga, chapter, total: 0).fraction,
      isNull,
    );
  });
  test('recovery hints avoid exposing raw source error data', () {
    expect(recoveryHint('HTTP 429 /private'), isNot(contains('/private')));
    expect(recoveryHint('OPDS url missing'), contains('Kavita'));
    expect(recoveryHint('disk full'), contains('storage'));
    expect(recoveryHint(''), isNull);
  });
}
