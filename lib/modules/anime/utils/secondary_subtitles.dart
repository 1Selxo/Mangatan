import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:mangayomi/modules/anime/utils/audio_track_label.dart';
import 'package:mangayomi/modules/anime/utils/subtitle_track_support.dart';
import 'package:mangayomi/services/reading_profiles.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as p;

/// media_kit publishes two track slots, each of which can contain many lines.
String primarySubtitleText(List<String> slots) =>
    slots.isEmpty ? '' : slots.first.trim();

String secondaryTrackLabel(SubtitleTrack track) {
  if ((track.uri || track.data) &&
      (track.title ?? '').trim().isEmpty &&
      (track.language ?? '').trim().isEmpty) {
    return track.uri ? p.basename(track.id) : 'External subtitles';
  }
  return subtitleTrackLabel(track);
}

/// One instance per player. mpv owns timing and seeking for both tracks.
/// Only Flutter paints the secondary text so hiding it also works while paused.
class SecondarySubtitles extends ChangeNotifier {
  SecondarySubtitles(this._player, this._profile)
    : _onlyOnHover = _profile.get('secondaryHoverOnly', false);

  final ReadingProfile _profile;
  bool _onlyOnHover;
  bool get onlyOnHover => _onlyOnHover;

  Future<void> setOnlyOnHover(bool value) {
    _onlyOnHover = value;
    notifyListeners();
    return _profile.set('secondaryHoverOnly', value);
  }

  static const _textProperty = 'secondary-sub-text';
  static const _delayProperty = 'secondary-sub-delay';
  final NativePlayer _player;
  final _added = <SubtitleTrack, String>{};
  int _generation = 0;
  String? _nativeId;
  SubtitleTrack? _selected;
  String _text = '';
  bool _loading = false;
  int? _delayMs;
  int _delayRequest = 0;

  SubtitleTrack? get selected => _nativeId == null ? null : _selected;
  String get text => _text;
  bool get loading => _loading;
  int? get delayMs => _nativeId == null ? null : _delayMs;

  Future<int?> _readDelayMs(String property) async {
    try {
      final seconds = double.tryParse(await _player.getProperty(property));
      if (seconds == null || !seconds.isFinite) return null;
      return (seconds * 1000).round();
    } catch (_) {
      // Some older libmpv builds can show a second track but cannot delay it.
      return null;
    }
  }

  /// A null value copies the current primary delay once. The two controls
  /// remain independent after that.
  Future<void> setDelayMs(int? milliseconds) async {
    if (_loading || delayMs == null) return;
    final generation = _generation;
    final request = ++_delayRequest;
    bool stale() => generation != _generation || request != _delayRequest;
    final target = milliseconds ?? await _readDelayMs('sub-delay');
    if (stale()) return;
    if (target == null) throw StateError('Primary delay unavailable.');
    await _player.setProperty(_delayProperty, (target / 1000).toString());
    if (stale()) return;
    // media_kit does not report mpv_set_property_string failures.
    final actual = await _readDelayMs(_delayProperty);
    if (stale()) return;
    if (actual != target) {
      throw StateError('Could not change the secondary subtitle delay.');
    }
    _delayMs = actual;
    notifyListeners();
  }

  String? _nativeIdFor(SubtitleTrack track) =>
      track.data || track.uri ? _added[track] : track.id;

  /// Hide mpv's extra numeric entry for a file we added. Never merge two
  /// embedded tracks just because they have the same language or title.
  List<SubtitleTrack> choices(
    Iterable<SubtitleTrack> tracks, {
    required SubtitleTrack primary,
    required String primaryId,
  }) {
    final entries = <SubtitleTrack>{};
    for (final track in [...tracks, ..._added.keys]) {
      if (track.id == 'auto' ||
          track.id == 'no' ||
          track == primary ||
          _nativeIdFor(track) == primaryId ||
          _added.containsValue(track.id) ||
          isBitmapSubtitleCodec(track.codec)) {
        continue;
      }
      entries.add(track);
    }
    return entries.toList()..sort(
      (a, b) => secondaryTrackLabel(a).compareTo(secondaryTrackLabel(b)),
    );
  }

  // media_kit clears both slots when the primary changes, even when mpv
  // is still displaying the same secondary cue. Listen to the native cue
  // independently so that it survives that reset, including while paused.
  Future<void> _onText(String text) async {
    final next = text.trim();
    if (_nativeId == null || _text == next) return;
    _text = next;
    notifyListeners();
  }

  Future<void> _stopObserving() =>
      _player.unobserveProperty(_textProperty, waitForInitialization: false);

  Future<void> beforePrimaryChange(SubtitleTrack track) async {
    if (_nativeId != null &&
        (track == _selected || _nativeIdFor(track) == _nativeId)) {
      // mpv rejects assigning an already-selected secondary ID to sid.
      await select(null);
    }
  }

  Future<void> select(SubtitleTrack? track, {bool remember = true}) async {
    if (_loading) return;
    final generation = _generation;
    _delayRequest++;
    _loading = true;
    notifyListeners();
    try {
      String? id;
      if (track != null) {
        id = _nativeIdFor(track) ?? await _addExternal(track, generation);
        if (generation != _generation) return;
        if (id == await _player.getProperty('current-tracks/sub/id')) {
          throw StateError(
            'Choose a different track from the primary subtitles.',
          );
        }
        await _player.setProperty('secondary-sub-visibility', 'no');
      }
      if (generation != _generation) return;
      await _player.setProperty('secondary-sid', id ?? 'no');
      final active = await _player.getProperty('secondary-sid');
      if (generation != _generation) return;
      if (active != (id ?? 'no')) {
        throw StateError('Could not select the secondary subtitles.');
      }
      final wasActive = _nativeId != null;
      _selected = track;
      _nativeId = id;
      _text = '';
      _delayMs = null;
      if (id != null) {
        if (!wasActive) {
          await _player.observeProperty(
            _textProperty,
            _onText,
            waitForInitialization: false,
          );
        }
        if (generation != _generation) return;
        // A paused track might already have emitted the current cue.
        final cue = await _player.getProperty(_textProperty);
        if (generation != _generation) return;
        _text = cue.trim();
        final delay = await _readDelayMs(_delayProperty);
        if (generation != _generation) return;
        _delayMs = delay;
      } else if (wasActive) {
        await _stopObserving();
      }
      if (generation == _generation &&
          remember &&
          _profile.get('remember', true)) {
        // Keep only a language preference. A file, URL or raw subtitle payload
        // belongs to this episode and must never carry over to the next.
        final language = track?.language?.trim();
        await _profile.set(
          'secondarySubLanguage',
          language == null || const {'', 'auto', 'und'}.contains(language)
              ? null
              : language,
        );
      }
    } finally {
      if (generation == _generation) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  Future<String> _addExternal(SubtitleTrack track, int generation) async {
    var file = track.id;
    if (track.data) {
      final directory = await Directory.systemTemp.createTemp('mangatan-subs-');
      if (generation != _generation) {
        await directory.delete();
        throw StateError('Playback changed.');
      }
      _player.release.add(() async => directory.delete(recursive: true));
      file = p.join(directory.path, 'subtitles.srt');
      await File(file).writeAsString(track.id);
    }
    Future<int> trackCount() async =>
        int.parse(await _player.getProperty('track-list/count'));
    final before = await trackCount();
    if (generation != _generation) throw StateError('Playback changed.');
    // 'auto' registers the track without replacing the current primary.
    await _player.command([
      'sub-add',
      file,
      'auto',
      track.title ?? secondaryTrackLabel(track),
      track.language ?? 'auto',
    ]);
    final after = await trackCount();
    for (var i = before; i < after; i++) {
      final key = 'track-list/$i';
      if (await _player.getProperty('$key/type') != 'sub') continue;
      if (isBitmapSubtitleCodec(await _player.getProperty('$key/codec'))) {
        throw UnsupportedError('Secondary subtitles require a text track.');
      }
      final id = await _player.getProperty('$key/id');
      if (generation != _generation) throw StateError('Playback changed.');
      if (id.isNotEmpty) return _added[track] = id;
    }
    throw const FormatException('Could not load the subtitle file.');
  }

  /// Numeric IDs belong to one file. Preserve the choice across quality
  /// changes, but attach external subtitles again to the newly opened file.
  Future<void> resetForMedia() async {
    _generation++;
    _added.clear();
    _loading = false;
    _text = '';
    final active = _nativeId != null;
    _nativeId = null;
    if (active) {
      notifyListeners();
      await _stopObserving();
      await _player.setProperty('secondary-sid', 'no');
    }
  }

  Future<void> restore(
    List<SubtitleTrack> tracks, {
    SubtitleTrack? primary,
  }) async {
    if (_nativeId != null || _loading) return;
    final previous = _selected;
    if (previous != null && (previous.uri || previous.data)) {
      if (previous != primary) await select(previous, remember: false);
      return;
    }
    final language = _profile.get('remember', true)
        ? _profile.get<String?>('secondarySubLanguage', null)
        : null;
    if (previous == null && language == null) return;
    final matches = tracks.where(
      (t) =>
          t != primary &&
          t.id != 'auto' &&
          t.id != 'no' &&
          !isBitmapSubtitleCodec(t.codec) &&
          (previous != null
              ? t.title == previous.title && t.language == previous.language
              : t.language == language),
    );
    // A numeric ID is only useful for matching a known choice on reload.
    // Avoid guessing between dialogue and signs in the same language.
    final next =
        matches.where((t) => t.id == previous?.id).firstOrNull ??
        (matches.length == 1 ? matches.first : null);
    if (next != null) await select(next, remember: false);
  }

  @override
  void dispose() {
    _generation++;
    if (_nativeId != null) unawaited(_stopObserving());
    _nativeId = null;
    super.dispose();
  }
}
