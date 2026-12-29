import 'dart:io';

import 'package:mangayomi/utils/subtitle_encoding.dart';

class AnimeSubtitleCue {
  const AnimeSubtitleCue({
    required this.index,
    required this.text,
    required this.start,
    required this.end,
  });

  final int index;
  final String text;
  final Duration start;
  final Duration end;

  bool contains(Duration position) => position >= start && position <= end;
}

double _subtitleSpeed(double value) => value.isFinite && value > 0 ? value : 1;

/// Live subtitles arrive when displayed. Store the original track time so
/// seeking, mining and later speed/delay edits use the same timeline as SRT.
Duration subtitlePositionForPlayback(
  Duration playbackPosition, {
  required int subtitleDelayMs,
  double subtitleSpeed = 1,
}) {
  final adjusted = playbackPosition - Duration(milliseconds: subtitleDelayMs);
  return Duration(
    microseconds: (adjusted.inMicroseconds / _subtitleSpeed(subtitleSpeed))
        .round(),
  );
}

int? subtitleDelayForAdjacentCue({
  required List<AnimeSubtitleCue> cues,
  required Duration playbackPosition,
  required int currentDelayMs,
  required bool next,
  double subtitleSpeed = 1,
}) {
  if (cues.isEmpty) return null;
  final adjusted = playbackPosition - Duration(milliseconds: currentDelayMs);
  final speed = _subtitleSpeed(subtitleSpeed);
  const tolerance = Duration(milliseconds: 2);
  final lower = adjusted - tolerance;
  final upper = adjusted + tolerance;
  Duration? target;
  // A backwards seek appends live cues out of chronological order.
  for (final cue in cues) {
    final start = cue.start * speed;
    if (next
        ? start > upper && (target == null || start < target)
        : start < lower && (target == null || start > target)) {
      target = start;
    }
  }
  if (target == null) return null;
  return playbackPosition.inMilliseconds - target.inMilliseconds;
}

Duration subtitleCuePlaybackTime(
  AnimeSubtitleCue cue, {
  required int subtitleDelayMs,
  double subtitleSpeed = 1,
}) {
  final delayed =
      cue.start * _subtitleSpeed(subtitleSpeed) +
      Duration(milliseconds: subtitleDelayMs);
  return delayed.isNegative ? Duration.zero : delayed;
}

int activeSubtitleCueIndex({
  required List<AnimeSubtitleCue> cues,
  required Duration playbackPosition,
  required int subtitleDelayMs,
  double subtitleSpeed = 1,
}) {
  final subtitlePosition = subtitlePositionForPlayback(
    playbackPosition,
    subtitleDelayMs: subtitleDelayMs,
    subtitleSpeed: subtitleSpeed,
  );
  return cues.lastIndexWhere((cue) => cue.contains(subtitlePosition));
}

List<int> findSubtitleCueMatches({
  required List<AnimeSubtitleCue> cues,
  required String query,
  required bool ignoreWhitespace,
}) {
  String normalize(String value) {
    final lower = value.toLowerCase();
    return ignoreWhitespace ? lower.replaceAll(RegExp(r'\s+'), '') : lower;
  }

  final normalizedQuery = normalize(query.trim());
  if (normalizedQuery.isEmpty) return const [];
  return [
    for (var index = 0; index < cues.length; index++)
      if (normalize(cues[index].text).contains(normalizedQuery)) index,
  ];
}

String formatSubtitleCueTimestamp(Duration value) {
  final totalSeconds = value.inSeconds.clamp(0, 359999);
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  return '${hours.toString().padLeft(2, '0')}:'
      '${minutes.toString().padLeft(2, '0')}:'
      '${seconds.toString().padLeft(2, '0')}';
}

List<AnimeSubtitleCue> parseAnimeSubtitleFile(File file) {
  try {
    final decoded = decodeSubtitleBytes(file.readAsBytesSync());
    if (decoded == null) return const [];
    return parseAnimeSubtitleContent(file.path, decoded.text);
  } on FileSystemException {
    // A temporary sidecar may disappear between download and activation.
    return const [];
  }
}

List<AnimeSubtitleCue> parseAnimeSubtitleContent(
  String fileName,
  String content,
) {
  final normalized = content
      .replaceFirst('\ufeff', '')
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n');
  final lower = fileName.toLowerCase();
  final cues =
      lower.endsWith('.ass') ||
          lower.endsWith('.ssa') ||
          normalized.toLowerCase().contains('[events]')
      ? _parseAss(normalized)
      : _parseSrtOrVtt(normalized);
  return [
    for (var index = 0; index < cues.length; index++)
      AnimeSubtitleCue(
        index: index,
        text: cues[index].text,
        start: cues[index].start,
        end: cues[index].end,
      ),
  ];
}

List<AnimeSubtitleCue> _parseSrtOrVtt(String content) {
  final cues = <AnimeSubtitleCue>[];
  for (final block in content.split(RegExp(r'\n\s*\n'))) {
    final lines = block
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty && line != 'WEBVTT')
        .toList();
    final timeIndex = lines.indexWhere((line) => line.contains('-->'));
    if (timeIndex < 0) continue;
    final times = lines[timeIndex].split('-->');
    if (times.length < 2) continue;
    final start = _parseTimestamp(times[0]);
    final end = _parseTimestamp(times[1]);
    final text = _cleanSubtitleText(lines.skip(timeIndex + 1).join('\n'));
    if (start == null || text.isEmpty) continue;
    cues.add(
      AnimeSubtitleCue(
        index: cues.length,
        text: text,
        start: start,
        end: end != null && end > start
            ? end
            : start + const Duration(seconds: 5),
      ),
    );
  }
  return cues;
}

List<AnimeSubtitleCue> _parseAss(String content) {
  final cues = <AnimeSubtitleCue>[];
  var inEvents = false;
  var format = <String>[
    'layer',
    'start',
    'end',
    'style',
    'name',
    'marginl',
    'marginr',
    'marginv',
    'effect',
    'text',
  ];
  for (final rawLine in content.split('\n')) {
    final line = rawLine.trim();
    if (line.toLowerCase() == '[events]') {
      inEvents = true;
      continue;
    }
    if (line.startsWith('[') && line.endsWith(']')) {
      inEvents = false;
      continue;
    }
    if (!inEvents) continue;
    if (line.toLowerCase().startsWith('format:')) {
      format = line
          .substring(line.indexOf(':') + 1)
          .split(',')
          .map((value) => value.trim().toLowerCase())
          .toList();
      continue;
    }
    if (!line.toLowerCase().startsWith('dialogue:')) continue;
    final startIndex = format.indexOf('start');
    final endIndex = format.indexOf('end');
    final textIndex = format.indexOf('text');
    if (startIndex < 0 || endIndex < 0 || textIndex < 0) continue;
    final values = line.substring(line.indexOf(':') + 1).trimLeft().split(',');
    if (values.length < format.length) continue;
    if (values.length > format.length) {
      // Commas belong to the text. Keep any columns following it aligned.
      final textEnd = textIndex + 1 + values.length - format.length;
      final text = values.sublist(textIndex, textEnd).join(',');
      values.replaceRange(textIndex, textEnd, [text]);
    }
    final start = _parseTimestamp(values[startIndex]);
    final end = _parseTimestamp(values[endIndex]);
    final text = _cleanSubtitleText(values[textIndex]);
    if (start == null || text.isEmpty) continue;
    cues.add(
      AnimeSubtitleCue(
        index: cues.length,
        text: text,
        start: start,
        end: end != null && end > start
            ? end
            : start + const Duration(seconds: 5),
      ),
    );
  }
  return cues;
}

Duration? _parseTimestamp(String raw) {
  final token = raw.trim().split(RegExp(r'\s+')).first.replaceAll(',', '.');
  final parts = token.split(':');
  if (parts.length < 2) return null;
  final seconds = double.tryParse(parts.last);
  final minutes = int.tryParse(parts[parts.length - 2]);
  final hours = parts.length > 2 ? int.tryParse(parts[parts.length - 3]) : 0;
  if (seconds == null || minutes == null || hours == null) return null;
  final milliseconds =
      ((hours * 60.0 + minutes) * 60 + seconds) *
      Duration.millisecondsPerSecond;
  // double.tryParse also accepts NaN, infinity and overflowing exponents.
  const limit = 0x7fffffffffffffff ~/ Duration.microsecondsPerMillisecond;
  if (!milliseconds.isFinite || milliseconds.abs() >= limit) return null;
  return Duration(milliseconds: milliseconds.round());
}

String _cleanSubtitleText(String value) => value
    .replaceAll(RegExp(r'\{[^}]*\}'), '')
    .replaceAll(RegExp(r'<[^>]*>'), '')
    .replaceAll(r'\N', '\n')
    .replaceAll(r'\n', '\n')
    .replaceAll(r'\h', ' ')
    .trim();
