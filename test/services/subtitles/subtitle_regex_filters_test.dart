import 'package:mangayomi/modules/reader_common/subtitle_cues.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/services/subtitles/subtitle_regex_filters.dart';

void main() {
  test('applies Chimahon-compatible subtitle cleanup options', () {
    const options = SubtitleRegexFilterOptions(
      removeSpeakerNames: true,
      removeBracketedText: true,
      removeCurlyBracedText: true,
      removeUppercaseLines: true,
      removeMusicSymbols: true,
    );

    expect(
      applySubtitleRegexFilters(
        '(John): Hello ♪\n[SIREN]\n{position}World\nALL CAPS',
        options,
      ),
      'Hello\nWorld',
    );
  });

  test('merges lines and safely ignores an invalid custom regex', () {
    const options = SubtitleRegexFilterOptions(
      mergeMultiline: true,
      customRegexEnabled: true,
      customRegexPattern: '[',
    );

    expect(applySubtitleRegexFilters('one\n two', options), 'one two');
  });

  test('custom regex removes matching text', () {
    const options = SubtitleRegexFilterOptions(
      customRegexEnabled: true,
      customRegexPattern: r'\bNOTE:\s*',
    );

    expect(applySubtitleRegexFilters('NOTE: Keep this', options), 'Keep this');
  });

  test('handles Japanese speaker names, mode flags and Unicode classes', () {
    const options = SubtitleRegexFilterOptions(
      removeSpeakerNames: true,
      customRegexEnabled: true,
      customRegexPattern: r'(?i)^note:|\p{Nd}+',
    );
    expect(
      applySubtitleRegexFilters('（話者）こんにちは\nNote: ３回目\nNOTE: 42', options),
      'こんにちは\n回目',
    );
    expect(options.invalidPattern, isFalse);
    expect(options.copyWith(customRegexPattern: '[').invalidPattern, isTrue);
    expect(
      applySubtitleRegexFilters(
        '日本語',
        options.copyWith(customRegexPattern: '['),
      ),
      '日本語',
    );
  });

  test('list filtering keeps original timings and can be reversed', () {
    const cues = [
      AnimeSubtitleCue(
        index: 3,
        text: '[MUSIC]',
        start: Duration.zero,
        end: Duration(seconds: 1),
      ),
      AnimeSubtitleCue(
        index: 4,
        text: '[rain] Hello',
        start: Duration(seconds: 2),
        end: Duration(seconds: 3),
      ),
    ];
    final cue = filterSubtitleCues(
      cues,
      const SubtitleRegexFilterOptions(removeBracketedText: true),
    ).single;
    expect(cue.index, 4);
    expect(cue.start, cues.last.start);
    expect(cue.end, cues.last.end);
    expect(cue.text, 'Hello');
    expect(
      filterSubtitleCues(cues, const SubtitleRegexFilterOptions()),
      same(cues),
    );
    expect(cues.last.text, '[rain] Hello');
  });
}
