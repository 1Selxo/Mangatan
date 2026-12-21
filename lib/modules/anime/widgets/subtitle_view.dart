/// This file is a part of media_kit (https://github.com/media-kit/media-kit).
///
/// Copyright (c) 2021 & onwards, Hitesh Kumar Saini <saini123hitesh@gmail.com>.
/// All rights reserved.
/// Use of this source code is governed by MIT license that can be found in the LICENSE file.
// ignore_for_file: dangling_library_doc_comments, doc_directive_missing_closing_tag, deprecated_member_use

import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/modules/anime/providers/state_provider.dart';
import 'package:mangayomi/modules/anime/utils/secondary_subtitles.dart';
import 'package:mangayomi/modules/anime/utils/subtitle_track_support.dart';
import 'package:mangayomi/modules/mining/widgets/dictionary_lookup_popup.dart';
import 'package:mangayomi/modules/mining/widgets/dictionary_popup_aim.dart';
import 'package:mangayomi/services/mining/dictionary_profile.dart';
import 'package:mangayomi/services/mining/mining_models.dart';
import 'package:mangayomi/services/subtitles/subtitle_regex_filters.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

class CustomSubtitleView extends ConsumerStatefulWidget {
  final VideoController controller;
  final SubtitleViewConfiguration configuration;
  final Future<MiningContext> Function(String text)? miningContextBuilder;

  /// Resolves the dictionary profile for a lookup without building the
  /// mining context, whose video screenshot would delay every first hover
  /// on a cue.
  final Future<DictionaryProfile> Function()? lookupProfileBuilder;
  final bool paintSubtitle;

  const CustomSubtitleView({
    super.key,
    required this.controller,
    required this.configuration,
    this.miningContextBuilder,
    this.lookupProfileBuilder,
    this.paintSubtitle = true,
  });

  @override
  ConsumerState<CustomSubtitleView> createState() => _CustomSubtitleViewState();
}

class _CustomSubtitleViewState extends ConsumerState<CustomSubtitleView> {
  late TextStyle style = widget.configuration.style;
  late TextAlign textAlign = widget.configuration.textAlign;
  late EdgeInsets padding = widget.configuration.padding;
  late Duration duration = const Duration(milliseconds: 100);
  final GlobalKey _subtitleTextKey = GlobalKey();
  int _highlightStart = -1;
  int _highlightEnd = -1;
  int _highlightPopupGeneration = 0;
  Timer? _hoverLookupTimer;
  Timer? _hoverExitTimer;
  DictionaryPopupHandle? _hoverPopup;
  _SubtitleLookupSelection? _hoverSelection;
  bool _subtitleHovered = false;
  Offset? _lastHoverPosition;
  final _popupAim = DictionaryPopupAimGuard();
  bool _popupHovered = false;
  bool _resumeAfterHover = false;
  bool _popupPrewarmed = false;
  String _captureCueText = '';
  Future<MiningContext>? _captureContext;

  /// The cue last received from the player, to tell a new cue from the same
  /// one emitted again (mpv repeats it, on pause among other times).
  late String _lastCueText;

  /// Bumped for every hover lookup opened, so a superseded one neither
  /// dismisses its successor's popup nor resumes playback under it.
  int _hoverGeneration = 0;

  /// Lookups already started for words of the current cue.
  final Map<String, DictionaryLookupPrefetch> _hoverPrefetches = {};
  Future<DictionaryProfile>? _lookupProfile;

  /// Character boxes of the laid-out cue, measured once per layout rather
  /// than on every pointer move.
  _SubtitleGlyphBoxes? _glyphBoxes;

  /// How long the pointer rests on a word before its lookup starts, so a
  /// pointer sweeping across a line does not start one for every word.
  static const _hoverSettleDelay = Duration(milliseconds: 40);
  final List<Future<MiningContext>> _recentCaptureContexts = [];

  StreamSubscription<List<String>>? _subtitleSubscription;
  StreamSubscription<Track>? _trackSubscription;
  Timer? _nativeSubtitlePaintTimer;

  @override
  void initState() {
    super.initState();
    SubtitleRegexFilterState.options.addListener(_filtersChanged);
    unawaited(SubtitleRegexFilterState.initialize());
    _syncNativeSubtitlePaintSoon();
    _lastCueText = primarySubtitleText(widget.controller.player.state.subtitle);
    _subtitleSubscription = widget.controller.player.stream.subtitle.listen((
      value,
    ) {
      final text = primarySubtitleText(value);
      // The same cue again: nothing changed, and dismissing here would close
      // the popup the hover just opened and resume playback it paused.
      if (text == _lastCueText) return;
      _lastCueText = text;
      if (text != _captureCueText) _rotateCaptureContext(text);
      _hoverPrefetches.clear();
      _lookupProfile = null;
      _glyphBoxes = null;
      setState(_clearHighlight);
      _dismissHoverLookup(resume: true);
    });
    _trackSubscription = widget.controller.player.stream.track.listen((_) {
      _syncNativeSubtitlePaintSoon();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_desktopHoverEnabled && !_popupPrewarmed) {
      _popupPrewarmed = true;
      unawaited(DictionaryLookupPopup.prewarm(context));
    }
  }

  @override
  void dispose() {
    SubtitleRegexFilterState.options.removeListener(_filtersChanged);
    _subtitleSubscription?.cancel();
    _trackSubscription?.cancel();
    _nativeSubtitlePaintTimer?.cancel();
    _hoverLookupTimer?.cancel();
    _hoverExitTimer?.cancel();
    _popupAim.dispose();
    _hoverPopup?.dismiss();
    [
      ..._recentCaptureContexts,
      ?_captureContext,
    ].forEach(_disposeCaptureContext);
    if (_resumeAfterHover) {
      unawaited(widget.controller.player.play());
    }
    super.dispose();
  }

  void _filtersChanged() {
    if (!mounted) return;
    // Filtering changes glyph offsets even while playback is paused.
    _dismissHoverLookup(resume: true);
    _hoverPrefetches.clear();
    _lookupProfile = null;
    _glyphBoxes = null;
    setState(_clearHighlight);
  }

  bool get _desktopHoverEnabled =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.macOS);

  Future<MiningContext> _miningContextFor(String subtitleText) {
    final text = subtitleText.trim();
    if (_captureContext == null || _captureCueText != text) {
      _rotateCaptureContext(text);
    }
    return _captureContext ??= widget.miningContextBuilder!(subtitleText);
  }

  void _rotateCaptureContext(String text) {
    final previous = _captureContext;
    if (previous != null) {
      _recentCaptureContexts.add(previous);
      if (_recentCaptureContexts.length > 8) {
        _disposeCaptureContext(_recentCaptureContexts.removeAt(0));
      }
    }
    _captureCueText = text;
    _captureContext = null;
  }

  static void _disposeCaptureContext(Future<MiningContext> context) {
    unawaited(
      context.then((value) => value.sceneCapture?.dispose()).catchError((_) {}),
    );
  }

  void setPadding(
    EdgeInsets padding, {
    Duration duration = const Duration(milliseconds: 100),
  }) {
    if (this.duration != duration) {
      setState(() {
        this.duration = duration;
      });
    }
    setState(() {
      this.padding = padding;
    });
  }

  void _syncNativeSubtitlePaintSoon() {
    if (!widget.paintSubtitle) return;
    unawaited(_syncNativeSubtitlePaint());
    _nativeSubtitlePaintTimer?.cancel();
    _nativeSubtitlePaintTimer = Timer(
      const Duration(milliseconds: 250),
      () => unawaited(_syncNativeSubtitlePaint()),
    );
  }

  Future<void> _syncNativeSubtitlePaint() async {
    if (!widget.paintSubtitle) return;
    try {
      await updateNativeSubtitleVisibility(widget.controller.player);
    } catch (_) {}
  }

  void _clearHighlight() {
    _highlightStart = -1;
    _highlightEnd = -1;
  }

  void _clearHighlightIfNeeded() {
    if (_highlightStart != -1 || _highlightEnd != -1) {
      setState(_clearHighlight);
    }
  }

  RenderParagraph? get _visibleSubtitleParagraph {
    final renderObject = _subtitleTextKey.currentContext?.findRenderObject();
    return renderObject is RenderParagraph ? renderObject : null;
  }

  _SubtitleLookupSelection? _selectionAtPosition({
    required Offset globalPosition,
    required String subtitleText,
  }) {
    if (subtitleText.trim().isEmpty) return null;
    final paragraph = _visibleSubtitleParagraph;
    if (paragraph == null) return null;
    final selection = _lookupTextAtPosition(
      paragraph: paragraph,
      globalPosition: globalPosition,
      subtitleText: subtitleText,
    );
    if (selection.text.trim().isEmpty) {
      _clearHighlightIfNeeded();
      return null;
    }
    return selection;
  }

  Future<DictionaryPopupHandle?> _showLookupAtPosition(
    BuildContext context,
    Offset globalPosition,
    String subtitleText, {
    bool hoverTriggered = false,
    DictionaryLookupPrefetch? prefetch,
    Future<MiningContext>? miningContext,
    _SubtitleLookupSelection? knownSelection,
  }) async {
    final builder = widget.miningContextBuilder;
    if (builder == null || subtitleText.trim().isEmpty) return null;
    final paragraph = _visibleSubtitleParagraph;
    final selection =
        knownSelection ??
        (paragraph == null
            ? _SubtitleLookupSelection(
                text: subtitleText.trim(),
                start: 0,
                end: subtitleText.trim().length,
              )
            : _lookupTextAtPosition(
                paragraph: paragraph,
                globalPosition: globalPosition,
                subtitleText: subtitleText,
              ));
    if (selection.text.trim().isEmpty || !context.mounted) return null;
    final anchor = paragraph == null
        ? Rect.fromLTWH(globalPosition.dx, globalPosition.dy, 1, 1)
        : _lookupAnchorRect(paragraph: paragraph, selection: selection);
    final popupGeneration = ++_highlightPopupGeneration;
    final handle = await DictionaryLookupPopup.show(
      context: context,
      anchor: anchor,
      text: selection.text,
      miningContext: miningContext ?? _miningContextFor(subtitleText),
      prefetch: prefetch,
      // Native desktop WebViews can occasionally miss a MouseRegion exit.
      // Keep an outside click as a reliable escape hatch for hover popups.
      dismissOnOutsideTap: true,
      onMatchChanged: (count) {
        if (!mounted || count <= 0) return;
        setState(() {
          _highlightStart = selection.start;
          _highlightEnd = (selection.start + count).clamp(
            selection.start + 1,
            subtitleText.length,
          );
        });
      },
      onHoverChanged: hoverTriggered ? _onPopupHoverChanged : null,
    );
    if (handle != null) {
      unawaited(_clearHighlightWhenPopupDismissed(handle, popupGeneration));
    } else if (mounted && popupGeneration == _highlightPopupGeneration) {
      _clearHighlightIfNeeded();
    }
    return handle;
  }

  Future<void> _clearHighlightWhenPopupDismissed(
    DictionaryPopupHandle handle,
    int popupGeneration,
  ) async {
    await handle.dismissed;
    if (!mounted ||
        !subtitleHighlightDismissalIsCurrent(
          popupGeneration: popupGeneration,
          currentGeneration: _highlightPopupGeneration,
        )) {
      return;
    }
    _clearHighlightIfNeeded();
  }

  void _handleSubtitleHover({
    required BuildContext context,
    required Offset globalPosition,
    required String subtitleText,
  }) {
    _subtitleHovered = true;
    _hoverExitTimer?.cancel();
    // Shift holds the popup; moving toward it skips the words on the way.
    if (_hoverPopup != null && dictionaryPopupHoverFrozen()) {
      _hoverLookupTimer?.cancel();
      _popupAim.reset();
      return;
    }
    _lastHoverPosition = globalPosition;
    if (_popupAim.defer(globalPosition, (position) {
      if (!mounted || !_subtitleHovered || _lastHoverPosition != position) {
        return;
      }
      _handleSubtitleHover(
        context: context,
        globalPosition: position,
        subtitleText: subtitleText,
      );
    })) {
      _hoverLookupTimer?.cancel();
      return;
    }
    final selection = _selectionAtPosition(
      globalPosition: globalPosition,
      subtitleText: subtitleText,
    );
    if (selection == null) {
      _scheduleHoverDismiss();
      return;
    }
    if (_sameSelection(_hoverSelection, selection)) return;
    _clearHighlightIfNeeded();
    _hoverSelection = selection;
    _hoverLookupTimer?.cancel();
    _hoverLookupTimer = Timer(_hoverSettleDelay, () {
      unawaited(
        _openHoverLookup(
          context: context,
          selection: selection,
          subtitleText: subtitleText,
          globalPosition: globalPosition,
        ),
      );
    });
  }

  /// The lookup for [query] in the current cue, started once and reused when
  /// the pointer comes back to the same word.
  DictionaryLookupPrefetch _hoverPrefetch(
    String query,
    Future<MiningContext> miningContext,
  ) {
    final existing = _hoverPrefetches[query];
    if (existing != null) return existing;
    final profileBuilder = widget.lookupProfileBuilder;
    final prefetch = profileBuilder == null
        ? DictionaryLookupPopup.prefetch(query, miningContext: miningContext)
        : DictionaryLookupPopup.prefetch(
            query,
            profile: _lookupProfile ??= profileBuilder(),
          );
    unawaited(prefetch.results.then<void>((_) {}, onError: (_) {}));
    if (_hoverPrefetches.length >= 32) {
      _hoverPrefetches.remove(_hoverPrefetches.keys.first);
    }
    return _hoverPrefetches[query] = prefetch;
  }

  Future<void> _openHoverLookup({
    required BuildContext context,
    required _SubtitleLookupSelection selection,
    required String subtitleText,
    required Offset globalPosition,
  }) async {
    if (!mounted ||
        !_subtitleHovered ||
        !_sameSelection(_hoverSelection, selection) ||
        !context.mounted) {
      return;
    }
    final generation = ++_hoverGeneration;
    // Pausing keeps the cue on screen; the popup need not wait for mpv to
    // acknowledge it.
    if (widget.controller.player.state.playing && !_resumeAfterHover) {
      _resumeAfterHover = true;
      unawaited(widget.controller.player.pause());
    }
    final miningContext = _miningContextFor(subtitleText);
    // The popup host replaces whatever it shows in place, so the previous
    // word's popup is not dismissed first: closing it would flash the popup
    // and, through its watcher, resume playback between two words.
    final handle = await _showLookupAtPosition(
      context,
      globalPosition,
      subtitleText,
      hoverTriggered: true,
      prefetch: _hoverPrefetch(selection.text, miningContext),
      miningContext: miningContext,
      knownSelection: selection,
    );
    // A later word took over; its own lookup owns the popup and playback.
    if (!mounted || generation != _hoverGeneration) return;
    if (!_subtitleHovered && !_popupHovered) {
      handle?.dismiss();
      _hoverPopup = null;
      _hoverSelection = null;
      _resumeHoverPlayback();
      return;
    }
    _hoverPopup = handle;
    if (handle != null) {
      unawaited(_watchHoverPopup(handle, generation));
    } else {
      _resumeHoverPlayback();
    }
  }

  Future<void> _watchHoverPopup(
    DictionaryPopupHandle handle,
    int generation,
  ) async {
    await handle.dismissed;
    if (!mounted ||
        generation != _hoverGeneration ||
        !identical(_hoverPopup, handle)) {
      return;
    }
    _hoverPopup = null;
    _popupHovered = false;
    _hoverSelection = null;
    _clearHighlightIfNeeded();
    _resumeHoverPlayback();
  }

  void _onPopupHoverChanged(bool hovered) {
    _popupHovered = hovered;
    if (hovered) {
      _hoverExitTimer?.cancel();
    } else {
      _scheduleHoverDismiss();
    }
  }

  void _scheduleHoverDismiss() {
    _hoverExitTimer?.cancel();
    _hoverExitTimer = Timer(const Duration(milliseconds: 220), () {
      if (_hoverPopup != null && dictionaryPopupHoverFrozen()) {
        // Check again once Shift is released.
        _scheduleHoverDismiss();
        return;
      }
      if (!_subtitleHovered && !_popupHovered) {
        _dismissHoverLookup(resume: true);
        if (mounted && padding != widget.configuration.padding) {
          setState(() => padding = widget.configuration.padding);
        }
      }
    });
  }

  void _dismissHoverLookup({required bool resume}) {
    _hoverLookupTimer?.cancel();
    _hoverGeneration++;
    _hoverExitTimer?.cancel();
    _hoverSelection = null;
    final popup = _hoverPopup;
    _hoverPopup = null;
    popup?.dismiss();
    if (resume) _resumeHoverPlayback();
  }

  void _resumeHoverPlayback() {
    if (!_resumeAfterHover) return;
    _resumeAfterHover = false;
    unawaited(widget.controller.player.play());
  }

  Rect _lookupAnchorRect({
    required RenderParagraph paragraph,
    required _SubtitleLookupSelection selection,
  }) {
    final rects = _paragraphSelectionRects(
      paragraph,
      selection.start,
      selection.end,
    );
    if (rects.isEmpty) {
      return paragraph.localToGlobal(Offset.zero) & paragraph.size;
    }
    final local = rects.reduce(
      (value, element) => value.expandToInclude(element),
    );
    return paragraph.localToGlobal(local.topLeft) & local.size;
  }

  _SubtitleLookupSelection _lookupTextAtPosition({
    required RenderParagraph paragraph,
    required Offset globalPosition,
    required String subtitleText,
  }) {
    var glyphs = _glyphBoxes;
    if (glyphs == null || !glyphs.matches(paragraph, subtitleText)) {
      glyphs = _glyphBoxes = _SubtitleGlyphBoxes.measure(
        paragraph,
        subtitleText,
      );
    }
    final position = _nearestLookupOffset(
      glyphs.boxes,
      paragraph.globalToLocal(globalPosition),
    );
    if (position == null) {
      return const _SubtitleLookupSelection(text: '', start: 0, end: 0);
    }
    return _extractSubtitleLookupSelection(subtitleText, position);
  }

  @override
  Widget build(BuildContext context) {
    style = widget.configuration.style;
    textAlign = widget.configuration.textAlign;
    // Keep the text under the pointer and the popup on its original anchor
    // when the controls fade during a lookup.
    if (!_subtitleHovered && _hoverPopup == null && _highlightStart < 0) {
      padding = widget.configuration.padding;
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScaler =
            widget.configuration.textScaler ?? _subtitleTextScaler(constraints);
        final subtitleText = applySubtitleRegexFilters(
          _lastCueText,
          SubtitleRegexFilterState.options.value,
        );
        final rawSubtitleStyle = widget.paintSubtitle
            ? style
            : style.copyWith(
                color: Colors.transparent,
                backgroundColor: Colors.transparent,
                shadows: const [],
              );
        final text = _CrispSubtitleText(
          textKey: _subtitleTextKey,
          text: subtitleText,
          style: rawSubtitleStyle,
          textAlign: textAlign,
          textScaler: textScaler,
          outlineColor: _subtitleOutlineColor(rawSubtitleStyle),
          outlineWidth: _subtitleOutlineWidth(rawSubtitleStyle),
          highlightStart: _highlightStart,
          highlightEnd: _highlightEnd,
        );
        return AnimatedPadding(
          padding: padding,
          duration: duration,
          child: Align(
            alignment: Alignment.bottomCenter,
            child:
                subtitleText.trim().isEmpty ||
                    widget.miningContextBuilder == null
                ? text
                : MouseRegion(
                    cursor: SystemMouseCursors.click,
                    onEnter: (_) {
                      if (_desktopHoverEnabled) _subtitleHovered = true;
                    },
                    onHover: (event) {
                      if (_desktopHoverEnabled) {
                        _handleSubtitleHover(
                          context: context,
                          globalPosition: event.position,
                          subtitleText: subtitleText,
                        );
                      } else {
                        _clearHighlightIfNeeded();
                      }
                    },
                    onExit: (_) {
                      if (_desktopHoverEnabled) {
                        _subtitleHovered = false;
                        _popupAim.reset();
                        _scheduleHoverDismiss();
                      } else {
                        _clearHighlightIfNeeded();
                      }
                    },
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTapDown: (_) => _clearHighlightIfNeeded(),
                      onTapUp: (details) {
                        _hoverLookupTimer?.cancel();
                        unawaited(
                          _showLookupAtPosition(
                            context,
                            details.globalPosition,
                            subtitleText,
                          ),
                        );
                      },
                      child: text,
                    ),
                  ),
          ),
        );
      },
    );
  }
}

@visibleForTesting
bool subtitleHighlightDismissalIsCurrent({
  required int popupGeneration,
  required int currentGeneration,
}) => popupGeneration == currentGeneration;

_SubtitleLookupSelection _extractSubtitleLookupSelection(
  String text,
  int offset,
) {
  if (text.isEmpty) {
    return const _SubtitleLookupSelection(text: '', start: 0, end: 0);
  }
  var start = offset.clamp(0, text.length - 1).toInt();
  while (start < text.length && _isLookupBoundary(text[start])) {
    start++;
  }
  if (start >= text.length) {
    return const _SubtitleLookupSelection(text: '', start: 0, end: 0);
  }
  if (_isAsciiWord(text[start])) {
    while (start > 0 && _isAsciiWord(text[start - 1])) {
      start--;
    }
  }
  var end = start;
  while (end < text.length &&
      !_isLookupBoundary(text[end]) &&
      end - start < 80) {
    end++;
  }
  return _SubtitleLookupSelection(
    text: text.substring(start, end).trim(),
    start: start,
    end: end,
  );
}

const _subtitleSeekBarClearance = 12.0;

double subtitleBottomInsetForSeekBar({
  required double playerHeight,
  required double seekBarTop,
}) => max(0, playerHeight - seekBarTop + _subtitleSeekBarClearance);

/// Reserve space for the timeline only while it is on screen. Using layout
/// padding keeps the lookup hit area aligned with the text at lower positions.
double subtitleBottomInset({
  required double seekBarInset,
  required int position,
  double safeBottom = 0,
}) => max(seekBarInset, safeBottom + max(0.0, 24.0 + position));

@visibleForTesting
({String text, int start, int end}) subtitleLookupSelectionForTesting(
  String text,
  int offset,
) {
  final selection = _extractSubtitleLookupSelection(text, offset);
  return (text: selection.text, start: selection.start, end: selection.end);
}

@visibleForTesting
List<Rect> subtitleHighlightRectsForTesting({
  required String text,
  required int start,
  required int end,
  double maxWidth = 600,
}) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: const TextStyle(fontSize: 40)),
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: maxWidth);
  return _textSelectionRects(painter, text, start, end);
}

class _SubtitleLookupSelection {
  const _SubtitleLookupSelection({
    required this.text,
    required this.start,
    required this.end,
  });

  final String text;
  final int start;
  final int end;
}

bool _sameSelection(
  _SubtitleLookupSelection? left,
  _SubtitleLookupSelection right,
) => left != null && left.start == right.start && left.end == right.end;

/// The character boxes of one laid-out cue, with the offsets they belong to.
/// Lookup boundaries (spaces, punctuation) are left out, as a lookup never
/// starts on one.
class _SubtitleGlyphBoxes {
  _SubtitleGlyphBoxes._(this.paragraph, this.text, this.size, this.boxes);

  factory _SubtitleGlyphBoxes.measure(RenderParagraph paragraph, String text) {
    final boxes = <(int, Rect)>[];
    for (var offset = 0; offset < text.length; offset++) {
      if (_isLookupBoundary(text[offset])) continue;
      for (final box in paragraph.getBoxesForSelection(
        TextSelection(baseOffset: offset, extentOffset: offset + 1),
        boxHeightStyle: ui.BoxHeightStyle.tight,
        boxWidthStyle: ui.BoxWidthStyle.tight,
      )) {
        final rect = box.toRect();
        if (rect.width > 0 && rect.height > 0) boxes.add((offset, rect));
      }
    }
    return _SubtitleGlyphBoxes._(paragraph, text, paragraph.size, boxes);
  }

  final RenderParagraph paragraph;
  final String text;
  final Size size;
  final List<(int, Rect)> boxes;

  bool matches(RenderParagraph paragraph, String text) =>
      identical(this.paragraph, paragraph) &&
      this.text == text &&
      size == paragraph.size;
}

int? _nearestLookupOffset(List<(int, Rect)> boxes, Offset position) {
  int? nearest;
  double nearestScore = double.infinity;
  for (final (offset, rect) in boxes) {
    final dx = position.dx < rect.left
        ? rect.left - position.dx
        : position.dx > rect.right
        ? position.dx - rect.right
        : 0.0;
    final dy = position.dy < rect.top
        ? rect.top - position.dy
        : position.dy > rect.bottom
        ? position.dy - rect.bottom
        : 0.0;
    final horizontalLimit = (rect.width * 0.9).clamp(8.0, 28.0);
    final verticalLimit = (rect.height * 0.8).clamp(10.0, 30.0);
    if (dx > horizontalLimit || dy > verticalLimit) continue;
    final centerDistance =
        (position.dx - rect.center.dx).abs() +
        (position.dy - rect.center.dy).abs() * 0.55;
    final score = dx * 2.2 + dy * 1.4 + centerDistance * 0.2;
    if (score < nearestScore) {
      nearest = offset;
      nearestScore = score;
    }
  }
  return nearest;
}

List<Rect> _paragraphSelectionRects(
  RenderParagraph paragraph,
  int start,
  int end,
) {
  if (start >= end) return const [];
  return paragraph
      .getBoxesForSelection(
        TextSelection(baseOffset: start, extentOffset: end),
        boxHeightStyle: ui.BoxHeightStyle.tight,
        boxWidthStyle: ui.BoxWidthStyle.tight,
      )
      .map((box) => box.toRect())
      .where((rect) => rect.width > 0 && rect.height > 0)
      .toList();
}

List<Rect> _textSelectionRects(
  TextPainter painter,
  String text,
  int start,
  int end,
) {
  final safeStart = start.clamp(0, text.length);
  final safeEnd = end.clamp(safeStart, text.length);
  if (safeStart >= safeEnd) return const [];
  final rects = <Rect>[];
  for (var offset = safeStart; offset < safeEnd; offset++) {
    if (text[offset].trim().isEmpty) continue;
    final boxes = painter.getBoxesForSelection(
      TextSelection(baseOffset: offset, extentOffset: offset + 1),
      boxHeightStyle: ui.BoxHeightStyle.tight,
      boxWidthStyle: ui.BoxWidthStyle.tight,
    );
    for (final box in boxes) {
      final rect = box.toRect();
      if (rect.width > 0 && rect.height > 0) rects.add(rect);
    }
  }
  final merged = <Rect>[];
  for (final rect in rects) {
    final line = merged.indexWhere(
      (candidate) =>
          (candidate.top - rect.top).abs() < 2 &&
          (candidate.bottom - rect.bottom).abs() < 2,
    );
    if (line < 0) {
      merged.add(rect);
    } else {
      merged[line] = merged[line].expandToInclude(rect);
    }
  }
  return merged;
}

bool _isAsciiWord(String value) {
  final code = value.codeUnitAt(0);
  return (code >= 0x30 && code <= 0x39) ||
      (code >= 0x41 && code <= 0x5a) ||
      (code >= 0x61 && code <= 0x7a) ||
      code == 0x27 ||
      code == 0x2d;
}

final _lookupBoundaryPattern = RegExp(
  r'[\s\u3001\u3002\uff01\uff1f!?\u300c\u300d\u300e\u300f\uff08\uff09()\[\]{}.,;:\u30fb\u2026]',
);

bool _isLookupBoundary(String value) => _lookupBoundaryPattern.hasMatch(value);

TextScaler _subtitleTextScaler(BoxConstraints constraints) {
  final area = constraints.maxWidth * constraints.maxHeight;
  return TextScaler.linear(sqrt((area / (1920 * 1080)).clamp(0.0, 1.0)));
}

/// The top cue has its own hit area, independent of the primary subtitle's
/// dictionary gestures. Keep the area in the tree even between cues.
class SecondarySubtitleOverlay extends StatefulWidget {
  const SecondarySubtitleOverlay({
    super.key,
    required this.text,
    required this.style,
    required this.onlyOnHover,
  });

  final String text;
  final TextStyle style;
  final bool onlyOnHover;

  @override
  State<SecondarySubtitleOverlay> createState() =>
      _SecondarySubtitleOverlayState();
}

class _SecondarySubtitleOverlayState extends State<SecondarySubtitleOverlay> {
  bool _hovered = false;
  int? _touch;

  @override
  void didUpdateWidget(SecondarySubtitleOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.onlyOnHover) {
      _hovered = false;
      _touch = null;
    }
  }

  void _release(PointerEvent event) {
    if (_touch == event.pointer) setState(() => _touch = null);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final visible = !widget.onlyOnHover || _hovered || _touch != null;
      // A press to read the translation must not also trigger the mobile
      // player's long-press speed shortcut. Let desktop clicks pass through.
      final mobile =
          defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS;
      final cue = IgnorePointer(
        child: Opacity(
          opacity: visible ? 1 : 0,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: constraints.maxWidth * 0.6,
              minHeight: 48,
            ),
            child: Align(
              widthFactor: 1,
              heightFactor: 1,
              child: _CrispSubtitleText(
                text: widget.text,
                style: widget.style,
                textAlign: TextAlign.center,
                textScaler: _subtitleTextScaler(constraints),
                outlineColor: _subtitleOutlineColor(widget.style),
                outlineWidth: _subtitleOutlineWidth(widget.style),
                highlightStart: -1,
                highlightEnd: -1,
              ),
            ),
          ),
        ),
      );
      return SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              min(64, constraints.maxHeight * 0.15),
              16,
              0,
            ),
            child: !widget.onlyOnHover
                ? cue
                : MouseRegion(
                    opaque: mobile,
                    hitTestBehavior: HitTestBehavior.translucent,
                    onEnter: (_) => setState(() => _hovered = true),
                    onExit: (_) => setState(() => _hovered = false),
                    child: Listener(
                      behavior: mobile
                          ? HitTestBehavior.opaque
                          : HitTestBehavior.translucent,
                      onPointerDown: (event) {
                        if (event.kind == ui.PointerDeviceKind.touch) {
                          setState(() => _touch = event.pointer);
                        }
                      },
                      onPointerUp: _release,
                      onPointerCancel: _release,
                      child: cue,
                    ),
                  ),
          ),
        ),
      );
    },
  );
}

class _CrispSubtitleText extends StatelessWidget {
  const _CrispSubtitleText({
    this.textKey,
    required this.text,
    required this.style,
    required this.textAlign,
    required this.textScaler,
    required this.outlineColor,
    required this.outlineWidth,
    required this.highlightStart,
    required this.highlightEnd,
  });

  final GlobalKey? textKey;
  final String text;
  final TextStyle style;
  final TextAlign textAlign;
  final TextScaler textScaler;
  final Color outlineColor;
  final double outlineWidth;
  final int highlightStart;
  final int highlightEnd;

  @override
  Widget build(BuildContext context) {
    final fillColor = style.color ?? Colors.white;
    final outlineVisible =
        outlineWidth > 0 && fillColor.a > 0 && outlineColor.a > 0;
    final highlightColor = highlightStart >= 0 && highlightEnd > highlightStart
        ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.45)
        : null;
    final highlightStyle = style.copyWith(
      color: Colors.transparent,
      backgroundColor: Colors.transparent,
      shadows: const [],
    );
    return Stack(
      alignment: Alignment.center,
      children: [
        if (highlightColor != null)
          Text.rich(
            _subtitleSpan(
              text: text,
              style: highlightStyle,
              highlightStart: highlightStart,
              highlightEnd: highlightEnd,
              highlightColor: highlightColor,
            ),
            textAlign: textAlign,
            textScaler: textScaler,
          ),
        if (outlineVisible)
          Text.rich(
            _subtitleSpan(
              text: text,
              style: _subtitleOutlineStyle(style, outlineColor, outlineWidth),
              highlightStart: -1,
              highlightEnd: -1,
            ),
            textAlign: textAlign,
            textScaler: textScaler,
          ),
        Text.rich(
          key: textKey,
          _subtitleSpan(
            text: text,
            style: style,
            highlightStart: -1,
            highlightEnd: -1,
          ),
          textAlign: textAlign,
          textScaler: textScaler,
        ),
      ],
    );
  }
}

TextSpan _subtitleSpan({
  required String text,
  required TextStyle style,
  required int highlightStart,
  required int highlightEnd,
  Color? highlightColor,
}) {
  final start = highlightStart.clamp(0, text.length).toInt();
  final end = highlightEnd.clamp(start, text.length).toInt();
  if (start >= end) return TextSpan(text: text, style: style);
  return TextSpan(
    style: style,
    children: [
      if (start > 0) TextSpan(text: text.substring(0, start)),
      TextSpan(
        text: text.substring(start, end),
        style: highlightColor == null
            ? style
            : style.copyWith(backgroundColor: highlightColor),
      ),
      if (end < text.length) TextSpan(text: text.substring(end)),
    ],
  );
}

Color _subtitleOutlineColor(TextStyle style) {
  if (style.decorationColor != null) return style.decorationColor!;
  final shadows = style.shadows;
  if (shadows != null && shadows.isNotEmpty) return shadows.first.color;
  return Colors.black;
}

TextStyle _subtitleOutlineStyle(
  TextStyle style,
  Color outlineColor,
  double outlineWidth,
) {
  return TextStyle(
    inherit: style.inherit,
    fontFamily: style.fontFamily,
    fontFamilyFallback: style.fontFamilyFallback,
    fontSize: style.fontSize,
    fontWeight: style.fontWeight,
    fontStyle: style.fontStyle,
    letterSpacing: style.letterSpacing,
    wordSpacing: style.wordSpacing,
    textBaseline: style.textBaseline,
    height: style.height,
    leadingDistribution: style.leadingDistribution,
    locale: style.locale,
    foreground: Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = outlineWidth
      ..color = outlineColor,
    fontFeatures: style.fontFeatures,
    fontVariations: style.fontVariations,
    decoration: style.decoration,
    decorationColor: style.decorationColor,
    decorationStyle: style.decorationStyle,
    decorationThickness: style.decorationThickness,
    overflow: style.overflow,
  );
}

double _subtitleOutlineWidth(TextStyle style) {
  if (style.decorationThickness != null) return style.decorationThickness!;
  final size = style.fontSize ?? 40;
  return automaticSubtitleOutlineThickness(size);
}

double automaticSubtitleOutlineThickness(double fontSize) =>
    max(2.0, min(3.4, fontSize * 0.075));

FontWeight subtitleFontWeight(PlayerSubtitleSettings settings) {
  final configured = settings.fontWeight;
  if (configured == null) {
    return (settings.useBold ?? true) ? FontWeight.bold : FontWeight.normal;
  }
  final index = ((configured.clamp(100, 900) / 100).round() - 1).clamp(
    0,
    FontWeight.values.length - 1,
  );
  return FontWeight.values[index];
}

double effectiveSubtitleOutlineThickness(PlayerSubtitleSettings settings) =>
    settings.outlineThickness ??
    automaticSubtitleOutlineThickness((settings.fontSize ?? 45).toDouble());

TextStyle subtitleTextStyleFromSettings(PlayerSubtitleSettings settings) {
  final borderColor = Color.fromARGB(
    settings.borderColorA ?? 255,
    settings.borderColorR ?? 0,
    settings.borderColorG ?? 0,
    settings.borderColorB ?? 0,
  );
  final shadowThickness = (settings.shadowThickness ?? 0)
      .clamp(0, 20)
      .toDouble();
  return TextStyle(
    fontSize: (settings.fontSize ?? 45).toDouble(),
    fontWeight: subtitleFontWeight(settings),
    fontStyle: settings.useItalic ?? false ? FontStyle.italic : null,
    color: Color.fromARGB(
      settings.textColorA ?? 255,
      settings.textColorR ?? 255,
      settings.textColorG ?? 255,
      settings.textColorB ?? 255,
    ),
    shadows: shadowThickness > 0
        ? [
            Shadow(
              color: borderColor,
              blurRadius: shadowThickness,
              offset: Offset.zero,
            ),
          ]
        : const [],
    backgroundColor: Color.fromARGB(
      settings.backgroundColorA ?? 0,
      settings.backgroundColorR ?? 0,
      settings.backgroundColorG ?? 0,
      settings.backgroundColorB ?? 0,
    ),
    // The custom subtitle painter reads these as outline metadata. With no
    // text decoration configured they do not alter the fill pass.
    decorationColor: borderColor,
    decorationThickness: effectiveSubtitleOutlineThickness(settings),
  );
}

class SubtitleAppearancePreview extends StatelessWidget {
  const SubtitleAppearancePreview({
    super.key,
    required this.settings,
    this.text = 'アあ安  Subtitle preview',
  });

  final PlayerSubtitleSettings settings;
  final String text;

  @override
  Widget build(BuildContext context) {
    final previewSize = (settings.fontSize ?? 45).clamp(16, 56).toDouble();
    final style = subtitleTextStyleFromSettings(settings)
        .copyWith(fontSize: previewSize);
    final outlineColor = _subtitleOutlineColor(style);
    final outlineWidth =
        settings.outlineThickness ??
        automaticSubtitleOutlineThickness(previewSize);
    return Stack(
      alignment: Alignment.center,
      children: [
        if (outlineWidth > 0 && outlineColor.a > 0)
          Text(
            text,
            textAlign: TextAlign.center,
            style: _subtitleOutlineStyle(style, outlineColor, outlineWidth),
          ),
        Text(text, textAlign: TextAlign.center, style: style),
      ],
    );
  }
}

TextStyle subtileTextStyle(WidgetRef ref) {
  return subtitleTextStyleFromSettings(
    ref.watch(subtitleSettingsStateProvider),
  );
}
