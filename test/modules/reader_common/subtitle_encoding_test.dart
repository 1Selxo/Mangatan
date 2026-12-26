import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mangayomi/modules/reader_common/subtitle_cues.dart';
import 'package:mangayomi/services/mining/jimaku_service.dart';

const _header =
    '[Events]\r\nDialogue: 0,0:00:02.00,0:00:04.50,Default,,0,0,0,,';
const _ass = '$_header日本語\r\n';

void main() {
  final formats = {
    'UTF-8 with BOM': utf8.encode('\ufeff$_ass'),
    'UTF-16 LE': [
      0xff,
      0xfe,
      for (final unit in _ass.codeUnits) ...[unit & 0xff, unit >> 8],
    ],
    'UTF-16 BE': [
      0xfe,
      0xff,
      for (final unit in _ass.codeUnits) ...[unit >> 8, unit & 0xff],
    ],
    'Shift JIS': [
      ...ascii.encode(_header),
      0x93,
      0xfa,
      0x96,
      0x7b,
      0x8c,
      0xea,
      0x0d,
      0x0a,
    ],
  };
  late Directory directory;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('subtitle-encoding-');
    addTearDown(() => directory.delete(recursive: true));
  });

  for (final entry in formats.entries) {
    test(
      'reads ${entry.key} ASS cues without changing the local file',
      () async {
        final file = File('${directory.path}/episode.jp.ass');
        await file.writeAsBytes(entry.value);
        final cue = parseAnimeSubtitleFile(file).single;
        expect(cue.text, '日本語');
        expect(cue.start, const Duration(seconds: 2));
        expect(cue.end, const Duration(milliseconds: 4500));
        expect(await file.readAsBytes(), entry.value);
      },
    );
  }

  test('skips invalid SRT timestamps without losing later cues', () {
    final cues = parseAnimeSubtitleContent('episode.srt', '''
00:00:NaN --> 00:00:02
invalid

00:00:1e307 --> 00:00:03
overflow

00:00:04 --> 00:00:06
日本語
''');
    expect(cues.single.text, '日本語');
    expect(cues.single.start, const Duration(seconds: 4));
  });

  test('ASS text with commas preserves trailing timing columns', () {
    final cues = parseAnimeSubtitleContent('episode.ass', '''
[Events]
Format: Text, Start, End
Dialogue: one,two,three,0:00:02.00,0:00:04.50
Dialogue: next,0:00:05.00,0:00:06.00
''');
    expect(cues.map((cue) => cue.text), ['one,two,three', 'next']);
    expect(cues.first.start, const Duration(seconds: 2));
    expect(cues.first.end, const Duration(milliseconds: 4500));
  });

  test(
    'UTF-16 accepts paired surrogates and literal replacement characters',
    () async {
      final file = File('${directory.path}/episode.jp.ass');
      await file.writeAsBytes([
        0xff,
        0xfe,
        for (final unit in '$_header𠮷\ufffd'.codeUnits) ...[
          unit & 0xff,
          unit >> 8,
        ],
      ]);
      expect(parseAnimeSubtitleFile(file).single.text, '𠮷\ufffd');
    },
  );

  test('Jimaku preserves unknown or truncated files and UTF-8 BOMs', () async {
    final invalid = [
      [...ascii.encode(_header), 0x93],
      [...formats['UTF-16 LE']!, 0x41],
      [...formats['UTF-16 BE']!, 0xd8, 0x00],
      [...formats['UTF-16 LE']!, 0x00, 0xdc],
      [0xff, 0xfe, 0x00, 0x00, 0x41, 0x00, 0x00, 0x00],
    ];
    final payloads = [...invalid, ...formats.values];
    final service = JimakuSubtitleService(
      client: MockClient((request) async {
        final index = int.parse(request.url.pathSegments.last);
        return http.Response.bytes(payloads[index], 200);
      }),
    );
    addTearDown(service.close);
    final files = await service.downloadFiles(
      apiKey: 'test',
      files: [
        for (var i = 0; i < payloads.length; i++)
          JimakuFile(
            url: Uri.parse('https://jimaku.cc/files/$i'),
            name: 'episode-$i.jp.ass',
            size: payloads[i].length,
            lastModified: '',
          ),
      ],
      outputDirectory: directory,
    );
    expect(files.length, payloads.length);
    for (var i = 0; i < invalid.length; i++) {
      expect(parseAnimeSubtitleFile(files[i]), isEmpty);
      expect(await files[i].readAsBytes(), invalid[i]);
    }
    expect(
      await files[invalid.length].readAsBytes(),
      formats['UTF-8 with BOM'],
    );
    for (final file in files.skip(invalid.length)) {
      expect(await file.readAsString(), _ass);
      expect(parseAnimeSubtitleFile(file).single.text, '日本語');
    }
  });
}
