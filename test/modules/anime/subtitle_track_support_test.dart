import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/modules/anime/utils/subtitle_track_support.dart';
import 'package:mangayomi/modules/reader_common/subtitle_cues.dart';
import 'package:media_kit/media_kit.dart';

void main() {
  test('remembered Off blocks automatic but not explicit Jimaku selection', () {
    final selection = PrimarySubtitleSelection();
    expect(selection.beginAutoJimaku(off: true), isFalse);
    final manual = selection.selectManually();
    expect(selection.isCurrent(manual), isTrue);
    selection.resetForMedia();
    expect(selection.isCurrent(manual), isFalse);
    expect(selection.beginAutoJimaku(off: false), isFalse);
  });

  test(
    'late Jimaku results yield to newer searches or track choices',
    () async {
      final selection = PrimarySubtitleSelection();
      expect(selection.beginAutoJimaku(off: false), isTrue);
      expect(selection.beginAutoJimaku(off: false), isFalse);
      final automatic = selection.revision;
      final download = Completer<void>();
      final apply = download.future.then((_) => selection.isCurrent(automatic));
      final search = selection.selectManually();
      expect(selection.isCurrent(search), isTrue);
      download.complete();
      expect(await apply, isFalse);
      final off = selection.selectManually();
      expect(selection.isCurrent(search), isFalse);
      expect(selection.isCurrent(off), isTrue);
    },
  );

  test('a new stream invalidates a pending automatic subtitle search', () {
    final selection = PrimarySubtitleSelection();
    expect(selection.beginAutoJimaku(off: false), isTrue);
    final pending = selection.revision;
    selection.resetForMedia();
    expect(selection.isCurrent(pending), isFalse);
    expect(selection.beginAutoJimaku(off: false), isTrue);
  });

  test('local subtitle files with identical names keep their own cues', () {
    final root = Directory.systemTemp.createTempSync('subtitle_tracks_');
    addTearDown(() => root.deleteSync(recursive: true));
    File write(String text) =>
        File.fromUri(root.createTempSync().uri.resolve('ja.srt'))
          ..writeAsStringSync('1\n00:00:01,000 --> 00:00:02,000\n$text\n');
    final first = write('first');
    final second = write('second');
    final jimaku = SubtitleTrack.uri(first.path, title: 'ja.srt');
    final tracks = {jimaku: parseAnimeSubtitleFile(first)};
    for (final id in [second.path, second.uri.toString()]) {
      final local = SubtitleTrack.uri(id, title: 'ja.srt');
      final selected = subtitleCuesForTrack(local, tracks);
      expect(selected.jimakuPath, isNull);
      expect(selected.cues.single.text, 'second');
    }
    second.writeAsStringSync('unrecognized');
    final changed = SubtitleTrack.uri(second.path, title: 'ja.srt');
    expect(subtitleCuesForTrack(changed, tracks).cues, isEmpty);
    final numeric = SubtitleTrack('3', 'ja.srt', 'ja');
    expect(subtitleCuesForTrack(numeric, tracks).jimakuPath, first.path);
    expect(subtitleCuesForTrack(numeric, tracks).cues.single.text, 'first');
    expect(subtitleCuesForTrack(numeric, {jimaku: const []}).cues, isEmpty);
  });

  test('recognizes supported bitmap subtitle codecs', () {
    for (final codec in [
      'hdmv_pgs_subtitle',
      'dvd_subtitle',
      'dvb_subtitle',
      'xsub',
      'HDMV_PGS_SUBTITLE',
    ]) {
      expect(isBitmapSubtitleCodec(codec), isTrue, reason: codec);
    }
  });

  test('leaves text, unknown, and absent subtitle codecs on custom path', () {
    for (final codec in ['ass', 'subrip', 'webvtt', 'unknown', '', null]) {
      expect(isBitmapSubtitleCodec(codec), isFalse, reason: '$codec');
    }
  });
}
