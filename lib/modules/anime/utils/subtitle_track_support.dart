import 'dart:io';

import 'package:mangayomi/modules/reader_common/subtitle_cues.dart';
import 'package:media_kit/media_kit.dart';

/// A pending restore or download must yield to a later user choice.
class PrimarySubtitleSelection {
  int _revision = 0;
  bool _manual = false;
  bool _autoAttempted = false;

  int get revision => _revision;

  bool isCurrent(int revision) => revision == _revision;

  int selectManually() {
    _manual = true;
    return ++_revision;
  }

  void resetForMedia() {
    _revision++;
    _autoAttempted = false;
  }

  bool beginAutoJimaku({required bool off}) {
    if (off || _manual || _autoAttempted) return false;
    _autoAttempted = true;
    return true;
  }
}

/// URI tracks have an exact identity. Only a numeric mpv track needs the
/// Jimaku title to recover its original path after selection in the menu.
({String? jimakuPath, List<AnimeSubtitleCue> cues}) subtitleCuesForTrack(
  SubtitleTrack track,
  Map<SubtitleTrack, List<AnimeSubtitleCue>> jimakuTracks,
) {
  for (final entry in jimakuTracks.entries) {
    if (track == entry.key ||
        (!track.uri && !track.data && track.title == entry.key.title)) {
      return (jimakuPath: entry.key.id, cues: entry.value);
    }
  }
  if (!track.uri) return (jimakuPath: null, cues: const []);
  final uri = Uri.tryParse(track.id);
  if (uri?.scheme != 'file' && track.id.contains('://')) {
    return (jimakuPath: null, cues: const []);
  }
  final file = uri?.scheme == 'file' ? File.fromUri(uri!) : File(track.id);
  return (jimakuPath: null, cues: parseAnimeSubtitleFile(file));
}

const bitmapSubtitleCodecs = <String>{
  'hdmv_pgs_subtitle',
  'dvd_subtitle',
  'dvb_subtitle',
  'xsub',
};

bool isBitmapSubtitleCodec(String? codec) {
  return bitmapSubtitleCodecs.contains(codec?.trim().toLowerCase());
}

Future<String?> activeSubtitleCodec(Player player) async {
  final fallback = player.state.track.subtitle.codec;
  final platform = player.platform;
  if (platform is! NativePlayer) return fallback;
  try {
    final codec = await platform.getProperty('current-tracks/sub/codec');
    if (codec.trim().isNotEmpty) return codec.trim();
  } catch (_) {}
  return fallback;
}

Future<bool> updateNativeSubtitleVisibility(Player player) async {
  final bitmap = isBitmapSubtitleCodec(await activeSubtitleCodec(player));
  final platform = player.platform;
  if (platform is NativePlayer) {
    await platform.setProperty('sub-visibility', bitmap ? 'yes' : 'no');
  }
  return bitmap;
}
