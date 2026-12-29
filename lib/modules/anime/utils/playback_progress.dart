import 'dart:async';

/// Imported and older rows can contain blank, fractional or invalid values.
Duration storedPlaybackTime(String? raw) {
  final ms = int.tryParse(raw?.trim() ?? '');
  const maxMs = 0x7fffffffffffffff ~/ Duration.microsecondsPerMillisecond;
  if (ms == null || ms <= 0 || ms > maxMs) return Duration.zero;
  return Duration(milliseconds: ms);
}

bool reachedPlaybackThreshold(
  Duration position,
  Duration? total,
  int percent,
) =>
    position > Duration.zero &&
    total != null &&
    total > Duration.zero &&
    position.inMilliseconds * 100 >=
        total.inMilliseconds * percent.clamp(0, 100);

/// MediaKit's duration stream is broadcast. Check the current duration
/// after open as well as future events, then consume this fallback once.
class PlaybackResume {
  Duration? _target;
  Timer? _timeout;
  bool get pending => _target != null;

  void begin(Duration position) {
    cancel();
    if (position <= Duration.zero) return;
    _target = position;
    _timeout = Timer(const Duration(seconds: 8), cancel);
  }

  Duration? takeSeek(Duration duration, Duration currentPosition) {
    final target = _target;
    if (target == null || duration <= Duration.zero) return null;
    cancel();
    return target < duration && currentPosition < target ? target : null;
  }

  void cancel() {
    _target = null;
    _timeout?.cancel();
    _timeout = null;
  }
}

/// Counts wall time during actual playback, independently of playback speed.
/// Checkpoints drain whole seconds once and retain the fractional remainder.
class PlaybackWatchTime {
  PlaybackWatchTime({Duration Function()? clock})
    : _clock = clock ?? _monotonicClock();

  static Duration Function() _monotonicClock() {
    final timer = Stopwatch()..start();
    return () => timer.elapsed;
  }

  final Duration Function() _clock;
  Duration? _started;
  Duration _pending = Duration.zero;

  void update({
    required bool playing,
    required bool buffering,
    required bool foreground,
    required bool pictureInPicture,
  }) {
    if (playing && !buffering && (foreground || pictureInPicture)) {
      _started ??= _clock();
    } else {
      stop();
    }
  }

  void stop() {
    final started = _started;
    if (started == null) return;
    _pending += _clock() - started;
    _started = null;
  }

  int takeSeconds() {
    final started = _started;
    if (started != null) {
      final now = _clock();
      _pending += now - started;
      _started = now;
    }
    final seconds = _pending.inSeconds;
    _pending -= Duration(seconds: seconds);
    return seconds;
  }
}
