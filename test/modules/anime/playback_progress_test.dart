import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/modules/anime/utils/playback_progress.dart';

void main() {
  testWidgets('resume works when duration arrives before or after open', (
    tester,
  ) async {
    final resume = PlaybackResume();
    const target = Duration(seconds: 15);
    const total = Duration(minutes: 1);
    resume.begin(target);
    expect(resume.takeSeek(total, Duration.zero), target);
    expect(resume.takeSeek(total, Duration.zero), isNull);
    resume.begin(target);
    expect(resume.takeSeek(Duration.zero, Duration.zero), isNull);
    expect(resume.pending, isTrue);
    expect(resume.takeSeek(total, Duration.zero), target);
    expect(resume.pending, isFalse);
    resume.begin(target);
    expect(resume.takeSeek(total, target), isNull);
    expect(resume.pending, isFalse);
    resume.begin(total);
    expect(resume.takeSeek(total, Duration.zero), isNull);
    resume.begin(target);
    await tester.pump(const Duration(seconds: 9));
    expect(resume.takeSeek(total, Duration.zero), isNull);
    resume.begin(target);
    resume.cancel();
    expect(resume.takeSeek(total, Duration.zero), isNull);
  });

  test('invalid imported timestamps are safe to resume', () {
    for (final value in [
      null,
      '',
      'invalid',
      '-1',
      '1.2',
      '9223372036854775807',
    ]) {
      expect(storedPlaybackTime(value), Duration.zero);
    }
    expect(storedPlaybackTime(' 15000 '), const Duration(seconds: 15));
  });

  test('a fractional-second clip uses the same watched percentage', () {
    const total = Duration(milliseconds: 800);
    expect(
      reachedPlaybackThreshold(const Duration(milliseconds: 599), total, 75),
      isFalse,
    );
    expect(
      reachedPlaybackThreshold(const Duration(milliseconds: 600), total, 75),
      isTrue,
    );
    expect(reachedPlaybackThreshold(total, Duration.zero, 75), isFalse);
    expect(reachedPlaybackThreshold(Duration.zero, total, 0), isFalse);
  });

  test('history excludes startup, pause, buffering and suspended playback', () {
    var now = Duration.zero;
    final watch = PlaybackWatchTime(clock: () => now);
    void state({
      bool playing = true,
      bool buffering = false,
      bool foreground = true,
      bool pip = false,
    }) {
      watch.update(
        playing: playing,
        buffering: buffering,
        foreground: foreground,
        pictureInPicture: pip,
      );
    }

    now += const Duration(seconds: 5);
    state();
    now += const Duration(milliseconds: 1800);
    state(playing: false);
    now += const Duration(seconds: 40);
    state(buffering: true);
    now += const Duration(seconds: 10);
    state();
    now += const Duration(milliseconds: 700);
    state(foreground: false);
    now += const Duration(seconds: 30);
    expect(watch.takeSeconds(), 2);
    expect(watch.takeSeconds(), 0);
    state(foreground: false, pip: true);
    now += const Duration(milliseconds: 650);
    expect(watch.takeSeconds(), 1);
    now += const Duration(seconds: 2);
    watch.stop();
    now += const Duration(seconds: 15);
    expect(watch.takeSeconds(), 2);
    expect(watch.takeSeconds(), 0);
  });
}
