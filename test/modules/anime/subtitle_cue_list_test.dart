import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/modules/anime/widgets/subtitle_cue_list.dart';

void main() {
  group('subtitle delay snapping', () {
    const cues = [
      AnimeSubtitleCue(
        index: 0,
        text: 'first',
        start: Duration(seconds: 5),
        end: Duration(seconds: 6),
      ),
      AnimeSubtitleCue(
        index: 1,
        text: 'second',
        start: Duration(seconds: 10),
        end: Duration(seconds: 11),
      ),
      AnimeSubtitleCue(
        index: 2,
        text: 'third',
        start: Duration(seconds: 15),
        end: Duration(seconds: 16),
      ),
    ];

    test('aligns the next subtitle start to playback', () {
      expect(
        subtitleDelayForAdjacentCue(
          cues: cues,
          playbackPosition: const Duration(seconds: 12),
          currentDelayMs: 2000,
          next: true,
        ),
        -3000,
      );
    });

    test('aligns the previous subtitle start to playback', () {
      expect(
        subtitleDelayForAdjacentCue(
          cues: cues,
          playbackPosition: const Duration(seconds: 12),
          currentDelayMs: 2000,
          next: false,
        ),
        7000,
      );
    });

    test('returns null at either end of the subtitle list', () {
      expect(
        subtitleDelayForAdjacentCue(
          cues: cues,
          playbackPosition: const Duration(seconds: 5),
          currentDelayMs: 0,
          next: false,
        ),
        isNull,
      );
    });

    test('a live cue round-trips through speed and delay exactly once', () {
      const displayed = Duration(milliseconds: 19500);
      const delay = -500;
      const speed = 2.0;
      final start = subtitlePositionForPlayback(
        displayed,
        subtitleDelayMs: delay,
        subtitleSpeed: speed,
      );
      expect(start, cues[1].start);
      expect(
        subtitleCuePlaybackTime(
          cues[1],
          subtitleDelayMs: delay,
          subtitleSpeed: speed,
        ),
        displayed,
      );
      expect(
        activeSubtitleCueIndex(
          cues: cues,
          playbackPosition: displayed + const Duration(milliseconds: 1500),
          subtitleDelayMs: delay,
          subtitleSpeed: speed,
        ),
        1,
      );
      expect(
        activeSubtitleCueIndex(
          cues: cues,
          playbackPosition: displayed - const Duration(milliseconds: 1),
          subtitleDelayMs: delay,
          subtitleSpeed: speed,
        ),
        -1,
      );
    });

    test('delay snaps to the closest live cue after a backward seek', () {
      final history = [cues[2], cues[0], cues[1]];
      int? snap(int position, bool next) => subtitleDelayForAdjacentCue(
        cues: history,
        playbackPosition: Duration(seconds: position),
        currentDelayMs: 1000,
        subtitleSpeed: 2,
        next: next,
      );
      expect(snap(11, true), -9000);
      expect(snap(31, false), 11000);
      expect(snap(31, true), isNull);
    });
  });

  test('parses and orders SRT cues for the subtitle side list', () {
    final cues = parseAnimeSubtitleContent('episode.srt', '''
1
00:00:01,200 --> 00:00:03,000
最初の字幕

2
00:00:04,500 --> 00:00:06,000
二番目の字幕
''');

    expect(cues, hasLength(2));
    expect(cues.first.text, '最初の字幕');
    expect(cues.first.start, const Duration(milliseconds: 1200));
    expect(cues.last.text, '二番目の字幕');
    expect(cues.last.contains(const Duration(seconds: 5)), isTrue);
  });

  test('parses ASS dialogue and removes style tags', () {
    final cues = parseAnimeSubtitleContent('episode.ass', '''
[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
Dialogue: 0,0:00:02.00,0:00:04.50,Default,,0,0,0,,{\\i1}字幕\\N二行目
''');

    expect(cues, hasLength(1));
    expect(cues.single.text, '字幕\n二行目');
    expect(cues.single.end, const Duration(milliseconds: 4500));
  });

  test('uses subtitle delay for timestamps, seeking, and active cue', () {
    const cue = AnimeSubtitleCue(
      index: 0,
      text: 'delayed',
      start: Duration(seconds: 10),
      end: Duration(seconds: 12),
    );

    expect(
      subtitleCuePlaybackTime(cue, subtitleDelayMs: 1500),
      const Duration(milliseconds: 11500),
    );
    expect(
      activeSubtitleCueIndex(
        cues: const [cue],
        playbackPosition: const Duration(seconds: 12),
        subtitleDelayMs: 1500,
      ),
      0,
    );
    expect(
      formatSubtitleCueTimestamp(const Duration(milliseconds: 11500)),
      '00:00:11',
    );
  });

  test('search can ignore whitespace like Memento', () {
    const cues = [
      AnimeSubtitleCue(
        index: 0,
        text: '日 本 語',
        start: Duration.zero,
        end: Duration(seconds: 1),
      ),
      AnimeSubtitleCue(
        index: 1,
        text: 'English line',
        start: Duration(seconds: 2),
        end: Duration(seconds: 3),
      ),
    ];

    expect(
      findSubtitleCueMatches(cues: cues, query: '日本語', ignoreWhitespace: false),
      isEmpty,
    );
    expect(
      findSubtitleCueMatches(cues: cues, query: '日本語', ignoreWhitespace: true),
      [0],
    );
  });
}
