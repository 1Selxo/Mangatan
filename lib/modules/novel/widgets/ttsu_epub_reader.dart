import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:mangayomi/main.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/modules/mining/reader_lookup_trigger.dart';
import 'package:mangayomi/modules/mining/widgets/dictionary_lookup_popup.dart';
import 'package:mangayomi/modules/mining/widgets/reader_ocr_overlay.dart';
import 'package:mangayomi/modules/novel/utils/novel_custom_fonts.dart';
import 'package:mangayomi/modules/novel/utils/novel_text.dart';
import 'package:mangayomi/modules/novel/widgets/novel_dictionary_selection.dart';
import 'package:mangayomi/modules/widgets/reader_browser.dart';
import 'package:mangayomi/services/download_manager/novel_images.dart';
import 'package:mangayomi/services/epub_reader_asset_server.dart';
import 'package:mangayomi/services/epub_chapter_metadata.dart';
import 'package:mangayomi/services/mining/mining_models.dart';
import 'package:mangayomi/services/mining/mining_preferences.dart';
import 'package:mangayomi/src/rust/api/epub.dart';
import 'package:mangayomi/utils/platform_utils.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

/// Shared layout for online chapters, downloads and imported EPUBs.
///
/// The paged layouts intentionally follow the same approach as Hoshi Reader:
/// CSS columns create one viewport-sized page at a time while the WebView
/// owns the page axis.  Keeping this separate from the Flutter chrome means
/// dictionary selection keeps working in every layout.
enum EpubReadingLayout {
  horizontalContinuous,
  horizontalPaged,
  verticalPaged,
  verticalContinuous;

  String get documentValue => switch (this) {
    EpubReadingLayout.horizontalContinuous => 'horizontal-scroll',
    EpubReadingLayout.horizontalPaged => 'horizontal-pages',
    EpubReadingLayout.verticalPaged => 'vertical-pages',
    EpubReadingLayout.verticalContinuous => 'vertical-scroll',
  };

  bool get isPaged =>
      this == EpubReadingLayout.horizontalPaged ||
      this == EpubReadingLayout.verticalPaged;

  bool get isVerticalWriting =>
      this == EpubReadingLayout.verticalPaged ||
      this == EpubReadingLayout.verticalContinuous;

  bool get usesHorizontalScroll =>
      this == EpubReadingLayout.horizontalPaged ||
      this == EpubReadingLayout.verticalContinuous;

  String get label => switch (this) {
    EpubReadingLayout.horizontalContinuous => 'Horizontal continuous',
    EpubReadingLayout.horizontalPaged => 'Horizontal paged',
    EpubReadingLayout.verticalPaged => 'Vertical paged',
    EpubReadingLayout.verticalContinuous => 'Vertical continuous',
  };

  static EpubReadingLayout fromAxes({
    required bool vertical,
    required bool paged,
  }) => switch ((vertical, paged)) {
    (false, false) => EpubReadingLayout.horizontalContinuous,
    (false, true) => EpubReadingLayout.horizontalPaged,
    (true, true) => EpubReadingLayout.verticalPaged,
    (true, false) => EpubReadingLayout.verticalContinuous,
  };
}

/// Controller for the shared novel reading surface.
///
/// The public API intentionally mirrors the Hoshi Reader bridge: callers ask
/// for reader operations instead of manipulating WebView state directly.
class HoshiNovelReaderController {
  ReaderBrowser? _webView;
  Offset? _pendingPointer;
  Object? _pointerDrain;

  /// Whether the page has the keyboard. Keys then reach the page directly
  /// and it turns its own pages; until it is clicked into, they reach the
  /// app instead, which has to turn them for it.
  final pageHasKeyboardFocus = ValueNotifier<bool>(false);

  void attach(ReaderBrowser controller) {
    if (identical(_webView, controller)) return;
    _pendingPointer = null;
    _pointerDrain = null;
    _webView = controller;
  }

  void detach(ReaderBrowser controller) {
    if (identical(_webView, controller)) {
      _webView = null;
      _pendingPointer = null;
      _pointerDrain = null;
      pageHasKeyboardFocus.value = false;
    }
  }

  /// Coalesce quick mouse moves. A slow or lost reply from a previous page
  /// must neither block the new browser nor consume its pending position.
  void forwardPointer(Offset position) {
    final browser = _webView;
    if (browser == null) return;
    _pendingPointer = position;
    if (_pointerDrain != null) return;
    final drain = _pointerDrain = Object();
    unawaited(_drainPointer(browser, drain));
  }

  void clearPendingPointer() => _pendingPointer = null;

  Future<void> _drainPointer(ReaderBrowser browser, Object drain) async {
    try {
      while (_pointerDrain == drain && _pendingPointer != null) {
        final position = _pendingPointer!;
        _pendingPointer = null;
        await browser.evaluateJavascript(
          source:
              'window.mangatanReader?.pointerAt?.(${position.dx}, ${position.dy});',
        );
      }
    } catch (_) {
      // A reload can replace the page mid-call. The next move retries.
    } finally {
      if (_pointerDrain == drain) _pointerDrain = null;
    }
  }

  Future<bool?> scrollBy(double logicalPixels) async {
    final webView = _webView;
    if (webView == null) return null;
    final value = await webView.evaluateJavascript(
      source: 'window.mangatanReader?.scrollByPixels($logicalPixels);',
    );
    return _javascriptNullableBool(value);
  }

  /// Returns `false` once the reader is already at the beginning/end of the
  /// chapter. The Flutter shell then performs the chapter transition.
  Future<bool?> scrollPage(int direction) async {
    final webView = _webView;
    if (webView == null) return null;
    final value = await webView.evaluateJavascript(
      source: 'window.mangatanReader?.scrollPage(${direction.sign});',
    );
    return _javascriptNullableBool(value);
  }

  Future<void> jumpToFraction(double fraction) async {
    final safeFraction = fraction.clamp(0.0, 1.0);
    await _webView?.evaluateJavascript(
      source: 'window.mangatanReader?.jumpToFraction($safeFraction);',
    );
  }

  Future<void> jumpToFragment(String fragment) async {
    final literal = jsonEncode(fragment);
    await _webView?.evaluateJavascript(
      source: 'window.mangatanReader?.jumpToFragment($literal);',
    );
  }

  Future<void> jumpToEpubSpine(
    int spineIndex, {
    bool isolateChapter = true,
  }) async {
    await _webView?.evaluateJavascript(
      source:
          'window.mangatanReader?.jumpToLogicalSpine($spineIndex, $isolateChapter);',
    );
  }

  Future<void> clearLogicalChapterIsolation() async {
    await _webView?.evaluateJavascript(
      source: 'window.mangatanReader?.clearLogicalTarget?.();',
    );
  }

  Future<bool?> jumpToAdjacentChapter(int direction) async {
    final value = await _webView?.evaluateJavascript(
      source:
          'window.mangatanReader?.jumpToAdjacentChapter(${direction.sign});',
    );
    return _javascriptNullableBool(value);
  }

  Future<void> jumpToBookmark(int chapterIndex, double progress) async {
    final safeProgress = progress.clamp(0.0, 1.0);
    await _webView?.evaluateJavascript(
      source:
          'window.mangatanReader?.jumpToBookmark($chapterIndex, $safeProgress);',
    );
  }

  Future<void> restorePreviewPosition({
    required int spineIndex,
    required int chapterIndex,
    required double chapterProgress,
  }) async {
    final safeProgress = chapterProgress.clamp(0.0, 1.0);
    await _webView?.evaluateJavascript(
      source:
          'window.mangatanReader?.restorePreviewPosition($spineIndex, $chapterIndex, $safeProgress);',
    );
  }

  // A scroll fraction changes meaning when text reflows around illustrations.
  Future<({int paragraph, int offset})?> visiblePassage() async {
    final value = await _webView?.evaluateJavascript(
      source:
          'JSON.stringify(window.mangatanReader?.visiblePassage() ?? null);',
    );
    if (value is! String || value.isEmpty) return null;
    try {
      return switch (jsonDecode(value)) {
        [int paragraph, int offset] when paragraph >= 0 && offset >= 0 => (
          paragraph: paragraph,
          offset: offset,
        ),
        _ => null,
      };
    } on FormatException {
      return null;
    }
  }

  Future<double> fraction() async {
    final value = await _webView?.evaluateJavascript(
      source: 'window.mangatanReader?.fraction() ?? 0;',
    );
    return _javascriptNumber(value);
  }

  Future<EpubReaderProgressSnapshot?> currentProgressSnapshot() async {
    final value = await _webView?.evaluateJavascript(
      source: 'JSON.stringify(window.mangatanReader?.metrics?.() ?? null);',
    );
    if (value is! String || value.isEmpty || value == 'null') return null;
    dynamic decoded;
    try {
      decoded = jsonDecode(value);
    } on FormatException {
      return null;
    }
    if (decoded is! Map) return null;
    return EpubReaderProgressSnapshot(
      offset: _javascriptNumber(decoded['offset']),
      maxOffset: _javascriptNumber(decoded['max']),
      chapterIndex: _javascriptNumber(decoded['chapterIndex']).toInt(),
      chapterProgress: _javascriptNumber(decoded['chapterProgress']),
      characterCount: _javascriptNumber(decoded['characterCount']).toInt(),
      spineIndex: _javascriptNumber(decoded['spineIndex']).toInt(),
    );
  }

  /// Reuse the visible document for search and speech. In particular a word
  /// boundary from TTS must never recreate the WebView or reset the page.
  Future<void> showPassage(NovelTextRange? range, {bool speech = false}) async {
    await _webView?.evaluateJavascript(
      source:
          'window.mangatanReader?.showPassage('
          '${range?.paragraph ?? -1}, ${range?.start ?? -1}, ${range?.end ?? -1}, $speech);',
    );
  }

  Future<bool?> setShiftLookupActive(bool active) async {
    final webView = _webView;
    if (webView == null) return null;
    final value = await webView.evaluateJavascript(
      source:
          'Boolean(window.mangatanReader?.setShiftLookupActive?.($active));',
    );
    return _javascriptNullableBool(value);
  }
}

class EpubReaderProgressSnapshot {
  const EpubReaderProgressSnapshot({
    required this.offset,
    required this.maxOffset,
    required this.chapterIndex,
    required this.chapterProgress,
    required this.characterCount,
    required this.spineIndex,
  });

  final double offset;
  final double maxOffset;
  final int chapterIndex;
  final double chapterProgress;
  final int characterCount;
  final int spineIndex;
}

/// Hoshi-style novel reader. Only an archive needs a spine and local assets.
///
/// EPUB documents are materialized into a short-lived private directory. The
/// reader uses a loopback origin on Windows and Linux and a file URL elsewhere.
/// This avoids WebView2's small `NavigateToString` limit, preserves
/// chapter-relative CSS/images, and prevents a large image from turning the
/// reader into an empty surface.
class HoshiNovelReader extends StatefulWidget {
  const HoshiNovelReader({
    super.key,
    required this.controller,
    required this.chapter,
    required this.html,
    this.book,
    this.chapterUri,
    this.onHighlight,
    this.onIllustration,
    this.hideReadings = false,
    this.onReady,
    required this.onFailure,
    required this.backgroundColor,
    required this.textColor,
    required this.fontSize,
    this.customFontKey,
    required this.lineHeight,
    required this.padding,
    required this.textAlign,
    required this.initialProgress,
    this.initialChapterIndex,
    this.initialChapterProgress,
    this.initialSpineIndex,
    this.previewSpineIndex,
    required this.tapToScroll,
    required this.paragraphSpacing,
    this.layout = EpubReadingLayout.horizontalContinuous,
    required this.onProgress,
    required this.onReaderTap,
    required this.onBackRequested,
    required this.onChapterRequested,
    required this.onChapterLinkRequested,
  });

  final HoshiNovelReaderController controller;
  final Chapter chapter;
  final String html;
  final EpubNovel? book;
  final Uri? chapterUri;
  final void Function(String text, NovelTextRange? range)? onHighlight;
  final ValueChanged<String>? onIllustration;
  final bool hideReadings;
  final VoidCallback? onReady;
  final ValueChanged<String> onFailure;
  final String backgroundColor;
  final String textColor;
  final double fontSize;

  /// Stored novel font setting; only user-imported fonts apply here, since
  /// the WebView cannot see Flutter-registered asset or Google fonts.
  final String? customFontKey;
  final double lineHeight;
  final double padding;
  final String textAlign;
  final double initialProgress;
  final int? initialChapterIndex;
  final double? initialChapterProgress;
  final int? initialSpineIndex;
  final int? previewSpineIndex;
  final bool tapToScroll;
  final double paragraphSpacing;
  final EpubReadingLayout layout;
  final void Function(
    double offset,
    double maxOffset,
    int chapterIndex,
    double chapterProgress,
    int characterCount,
    int spineIndex,
  )
  onProgress;
  final void Function(Offset position, Size viewport) onReaderTap;
  final VoidCallback onBackRequested;
  final void Function(int direction) onChapterRequested;
  final void Function(String chapterId) onChapterLinkRequested;

  @override
  State<HoshiNovelReader> createState() => _HoshiNovelReaderState();
}

/// Tracks one generated document, including the start of the native view.
/// WebView2 can fail before either onWebViewCreated or onLoadStop is called.
@visibleForTesting
class EpubDocumentLoad {
  EpubDocumentLoad(this.file, this.revision, VoidCallback onTimeout)
    : _timeout = Timer(const Duration(seconds: 20), onTimeout);

  final File file;
  final int revision;
  final Timer _timeout;
  bool _ready = false;
  bool get isReady => _ready;

  void markReady() {
    _timeout.cancel();
    _ready = true;
  }

  void dispose() => _timeout.cancel();
}

class _HoshiNovelReaderState extends State<HoshiNovelReader> {
  final GlobalKey _webViewKey = GlobalKey();
  ReaderBrowser? _webView;
  _EpubRenderBundle? _bundle;
  EpubDocumentLoad? _document;
  int _generation = 0;
  int _appearanceRevision = 0;
  bool _isPreparing = true;
  bool get _isReady => _document?.isReady ?? false;
  double? _restoreAfterReload;
  ({int paragraph, int offset})? _passageAfterReload;
  EpubReaderProgressSnapshot? _previewRestoreAfterReload;
  int _dictionaryGeneration = 0;
  DictionaryPopupSession _dictionarySession = DictionaryPopupSession();
  // Keeps cold opens covered until the generated document has applied its
  // exact bookmark or requested spine and reported the settled location.
  bool _initialLocationPending = true;
  DictionaryLookupPrefetch? _prefetchedLookup;
  DictionaryLookupTrigger _lookupTrigger = DictionaryLookupTrigger.leftClick;
  bool _additionalLeftClick = false;
  bool _lookupOnHover = false;
  Timer? _hoverDismissTimer;
  bool _hoveringPopup = false;

  String? get _chapterHref {
    if (isEpubNavigationChapter(widget.chapter)) return null;
    final chapterId = widget.chapter.url;
    if (chapterId == null || chapterId.isEmpty) return null;
    for (final epubChapter in widget.book?.chapters ?? const <EpubChapter>[]) {
      if (epubChapter.path == chapterId ||
          _normalizeEpubPath(epubChapter.href) ==
              _normalizeEpubPath(chapterId)) {
        return epubChapter.href;
      }
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    ReaderLookupTriggerState.trigger.addListener(
      _handleLookupPreferencesChanged,
    );
    ReaderLookupTriggerState.additionalLeftClick.addListener(
      _handleLookupPreferencesChanged,
    );
    ReaderOcrState.lookupOnHover.addListener(_handleLookupPreferencesChanged);
    unawaited(_prepareBundle());
  }

  void _handleLookupPreferencesChanged() {
    final trigger = ReaderLookupTriggerState.trigger.value;
    final additionalLeftClick =
        ReaderLookupTriggerState.additionalLeftClick.value;
    final lookupOnHover = isDesktop && ReaderOcrState.lookupOnHover.value;
    if (trigger == _lookupTrigger &&
        additionalLeftClick == _additionalLeftClick &&
        lookupOnHover == _lookupOnHover) {
      return;
    }
    _lookupTrigger = trigger;
    _additionalLeftClick = additionalLeftClick;
    _lookupOnHover = lookupOnHover;
    _cancelHoverDismiss();
    unawaited(_reloadAtCurrentPosition());
  }

  @override
  void didUpdateWidget(covariant HoshiNovelReader oldWidget) {
    super.didUpdateWidget(oldWidget);
    final browser = _webView;
    if (browser != null && oldWidget.controller != widget.controller) {
      oldWidget.controller.detach(browser);
      widget.controller.attach(browser);
    }
    final sourceChanged =
        oldWidget.chapter.id != widget.chapter.id ||
        oldWidget.book != widget.book;
    if (sourceChanged) {
      unawaited(_prepareBundle());
      return;
    }

    final appearanceChanged =
        oldWidget.html != widget.html ||
        oldWidget.hideReadings != widget.hideReadings ||
        oldWidget.backgroundColor != widget.backgroundColor ||
        oldWidget.textColor != widget.textColor ||
        oldWidget.fontSize != widget.fontSize ||
        oldWidget.customFontKey != widget.customFontKey ||
        oldWidget.lineHeight != widget.lineHeight ||
        oldWidget.padding != widget.padding ||
        oldWidget.textAlign != widget.textAlign ||
        oldWidget.tapToScroll != widget.tapToScroll ||
        oldWidget.paragraphSpacing != widget.paragraphSpacing ||
        oldWidget.layout != widget.layout;
    if (appearanceChanged) unawaited(_reloadAtCurrentPosition());
  }

  Future<void> _prepareBundle() async {
    final generation = ++_generation;
    if (mounted) {
      _detachBrowser();
      setState(() {
        _isPreparing = true;
        _initialLocationPending = true;
        _restoreAfterReload = null;
        _passageAfterReload = null;
        _previewRestoreAfterReload = null;
        _document?.dispose();
        _document = null;
      });
    }

    _EpubRenderBundle? bundle;
    try {
      await Future.wait([
        ReaderLookupTriggerState.initialize(),
        ReaderOcrState.initialize(),
      ]);
      if (!mounted || generation != _generation) return;
      _lookupTrigger = ReaderLookupTriggerState.trigger.value;
      _additionalLeftClick = ReaderLookupTriggerState.additionalLeftClick.value;
      _lookupOnHover = isDesktop && ReaderOcrState.lookupOnHover.value;
      bundle = await _EpubRenderBundle.create(
        book: widget.book,
        chapterHref: _chapterHref,
      );
      // A settings change during book extraction must not start a reload
      // using the previous chapter's bundle or cancel this preparation.
      late File document;
      while (mounted && generation == _generation) {
        final revision = _appearanceRevision;
        final fontUrl = await bundle.prepareCustomFont(
          widget.customFontKey,
          _chapterHref,
        );
        if (!mounted || generation != _generation) break;
        if (revision != _appearanceRevision) continue;
        document = await bundle.writeDocument(
          _buildDocument(bundle: bundle, customFontUrl: fontUrl),
          revision: generation,
        );
        if (revision == _appearanceRevision) break;
      }
      if (!mounted || generation != _generation) {
        await bundle.dispose();
        return;
      }

      final previous = _bundle;
      setState(() {
        _bundle = bundle;
        _beginDocumentLoad(document, generation);
        _isPreparing = false;
      });
      if (previous != null) unawaited(previous.dispose());
    } catch (error) {
      await bundle?.dispose();
      if (!mounted || generation != _generation) return;
      _fail(generation, error.toString());
    }
  }

  Future<void> _reloadAtCurrentPosition() async {
    _appearanceRevision++;
    final bundle = _bundle;
    if (_isPreparing || bundle == null) return;
    final generation = ++_generation;
    try {
      // A second settings change can arrive before the first replacement
      // document is ready. Keep the last visible position in that case.
      if (_isReady) {
        final controller = widget.controller;
        final preview = widget.previewSpineIndex != null;
        final snapshot = preview
            ? await controller.currentProgressSnapshot()
            : null;
        final passage = preview ? null : await controller.visiblePassage();
        if (!mounted || generation != _generation) return;
        final fraction = await controller.fraction();
        if (!mounted || generation != _generation) return;
        _restoreAfterReload = fraction;
        _previewRestoreAfterReload = snapshot;
        _passageAfterReload = passage;
      }
      final fontUrl = await bundle.prepareCustomFont(
        widget.customFontKey,
        _chapterHref,
      );
      if (!mounted || generation != _generation) return;
      final document = await bundle.writeDocument(
        _buildDocument(bundle: bundle, customFontUrl: fontUrl),
        revision: generation,
      );
      if (!mounted || generation != _generation) return;
      _detachBrowser();
      setState(() {
        _beginDocumentLoad(document, generation);
      });
    } catch (error) {
      _fail(generation, error.toString());
    }
  }

  void _beginDocumentLoad(File file, int generation) {
    _document?.dispose();
    _document = EpubDocumentLoad(file, generation, () {
      _fail(generation, 'The novel reader did not finish loading.');
    });
  }

  String _buildDocument({
    required _EpubRenderBundle bundle,
    required String? customFontUrl,
  }) {
    return buildTtsuEpubDocument(
      html: widget.html,
      book: widget.book,
      title: widget.chapter.name ?? widget.book?.name ?? '',
      chapterUri: widget.chapterUri,
      enableHighlights: widget.onHighlight != null,
      hideReadings: widget.hideReadings,
      backgroundColor: widget.backgroundColor,
      textColor: widget.textColor,
      fontSize: widget.fontSize,
      lineHeight: widget.lineHeight,
      padding: widget.padding,
      textAlign: widget.textAlign,
      initialProgress: _restoreAfterReload ?? widget.initialProgress,
      initialPassage: _passageAfterReload,
      initialChapterIndex: _initialLocationPending
          ? widget.initialChapterIndex
          : null,
      initialChapterProgress: _initialLocationPending
          ? widget.initialChapterProgress
          : null,
      initialSpineIndex: _initialLocationPending
          ? widget.initialSpineIndex
          : null,
      tapToScroll: widget.tapToScroll,
      paragraphSpacing: widget.paragraphSpacing,
      layout: widget.layout,
      lookupTrigger: _lookupTrigger,
      additionalLeftClick: isDesktop && _additionalLeftClick,
      lookupOnHover: _lookupOnHover,
      chapterHref: _chapterHref,
      resourceUrlFor: bundle.relativeUrlFor,
      customFontUrl: customFontUrl,
    );
  }

  @override
  void dispose() {
    ReaderLookupTriggerState.trigger.removeListener(
      _handleLookupPreferencesChanged,
    );
    ReaderLookupTriggerState.additionalLeftClick.removeListener(
      _handleLookupPreferencesChanged,
    );
    ReaderOcrState.lookupOnHover.removeListener(
      _handleLookupPreferencesChanged,
    );
    _document?.dispose();
    _document = null;
    _detachBrowser();
    final bundle = _bundle;
    if (bundle != null) unawaited(bundle.dispose());
    super.dispose();
  }

  void _detachBrowser() {
    final previous = _webView;
    _webView = null;
    if (previous != null) widget.controller.detach(previous);
    _cancelHoverDismiss();
    _hoveringPopup = false;
    // A chapter or settings change replaces the DOM and its lookup tokens.
    _dictionarySession.close();
    _dictionarySession = DictionaryPopupSession();
    _dictionaryGeneration++;
    _prefetchedLookup = null;
  }

  void _attach(ReaderBrowser controller, EpubDocumentLoad documentIdentity) {
    if (!mounted || documentIdentity != _document) return;
    if (_webView != null) _detachBrowser();
    _webView = controller;
    widget.controller.attach(controller);
    // Late messages from a replaced platform view must not save its
    // progress to the new chapter or signal readiness for the new DOM.
    void listen({
      required String handlerName,
      required ReaderHandler callback,
    }) {
      controller.addJavaScriptHandler(
        handlerName: handlerName,
        callback: (arguments) {
          if (!mounted || controller != _webView) return null;
          return callback(arguments);
        },
      );
    }

    listen(
      handlerName: 'readerProgress',
      callback: (arguments) {
        final data = _firstMap(arguments);
        if (data == null || !mounted) return;
        final offset = _javascriptNumber(data['offset']);
        final maxOffset = _javascriptNumber(data['max']);
        widget.onProgress(
          offset,
          maxOffset,
          _javascriptNumber(data['chapterIndex']).toInt(),
          _javascriptNumber(data['chapterProgress']),
          _javascriptNumber(data['characterCount']).toInt(),
          _javascriptNumber(data['spineIndex']).toInt(),
        );
      },
    );
    listen(
      handlerName: 'readerReady',
      callback: (_) {
        _ready(controller);
      },
    );
    listen(
      handlerName: 'readerTap',
      callback: (arguments) {
        final data = _firstMap(arguments);
        if (data == null || !mounted) return;
        widget.onReaderTap(
          Offset(_javascriptNumber(data['x']), _javascriptNumber(data['y'])),
          Size(
            _javascriptNumber(data['width']),
            _javascriptNumber(data['height']),
          ),
        );
      },
    );
    listen(
      handlerName: 'readerBack',
      callback: (_) {
        if (mounted) widget.onBackRequested();
      },
    );
    listen(
      handlerName: 'readerChapter',
      callback: (arguments) {
        final direction = _javascriptNumber(arguments.firstOrNull).toInt();
        if (direction != 0 && mounted) widget.onChapterRequested(direction);
      },
    );
    listen(
      handlerName: 'readerPrefetch',
      callback: (arguments) {
        final data = _firstMap(arguments);
        final text = data?['text']?.toString().trim() ?? '';
        if (text.isEmpty || text == _prefetchedLookup?.text) return false;
        final miningContext = _dictionaryMiningContext(text);
        final prefetch = DictionaryLookupPopup.prefetch(
          text,
          miningContext: miningContext,
        );
        _prefetchedLookup = prefetch;
        // Profile resolution and the offscreen render can each fail before
        // presentation. Neither should prevent a fresh lookup on the tap.
        unawaited(
          Future.wait<void>([
            prefetch.results.then<void>((_) {}),
            DictionaryLookupPopup.prepare(
              context: context,
              text: text,
              prefetch: prefetch,
              session: _dictionarySession,
            ),
          ], eagerError: true).then<void>(
            (_) {},
            onError: (Object _) {
              // A newer prefetch can have exactly the same text.
              if (identical(_prefetchedLookup, prefetch)) {
                _prefetchedLookup = null;
              }
            },
          ),
        );
        return true;
      },
    );
    listen(
      handlerName: 'readerHighlight',
      callback: (arguments) {
        final payload = arguments.firstOrNull;
        if (!mounted || payload is! Map) return;
        final text = payload['text'];
        if (text is! String || text.trim().isEmpty) return;
        final anchor = payload['anchor'];
        final range = switch (anchor) {
          [int paragraph, int start, int end] => (
            paragraph: paragraph,
            start: start,
            end: end,
          ),
          _ => null,
        };
        widget.onHighlight?.call(text.trim(), range);
      },
    );
    listen(
      handlerName: 'readerIllustration',
      callback: (arguments) {
        final key = arguments.firstOrNull?.toString() ?? '';
        if (mounted && key.isNotEmpty) widget.onIllustration?.call(key);
      },
    );
    listen(
      handlerName: 'readerDictionary',
      callback: (arguments) {
        // The page does not consume a reply. Release the native callback
        // before either the lookup or the popup can outlive this WebView.
        final data = _firstMap(arguments);
        if (data != null) unawaited(_showDictionary(data));
      },
    );
    listen(
      handlerName: 'readerDismissDictionary',
      callback: (_) {
        _cancelHoverDismiss();
        _resetPopupHover();
        _dictionaryGeneration++;
        return DictionaryLookupPopup.dismissActive();
      },
    );
    listen(
      handlerName: 'readerHoverMiss',
      callback: (_) => _scheduleHoverDismiss(),
    );
    listen(
      handlerName: 'readerKeyboardFocus',
      callback: (arguments) {
        widget.controller.pageHasKeyboardFocus.value =
            arguments.firstOrNull == true;
      },
    );
    listen(
      handlerName: 'readerHoverHit',
      callback: (_) => _cancelHoverDismiss(),
    );
    listen(
      handlerName: 'readerLink',
      callback: (arguments) async {
        final href = arguments.firstOrNull?.toString().trim() ?? '';
        if (href.isNotEmpty) await _handleLink(href);
      },
    );
  }

  void _handlePointerExit() {
    widget.controller.clearPendingPointer();
    if (!_lookupOnHover) return;
    unawaited(_evaluateLookupScript('window.mangatanReader?.pointerLeft?.();'));
  }

  void _handlePopupHover(bool hovered, {bool recheck = true}) {
    _hoveringPopup = hovered;
    if (hovered) _cancelHoverDismiss();
    unawaited(
      _evaluateLookupScript(
        'window.mangatanReader?.setPopupHovered?.($hovered, $recheck);',
      ),
    );
  }

  /// A popup can close under the pointer without reporting hover exit.
  void _resetPopupHover() {
    if (_hoveringPopup) _handlePopupHover(false, recheck: false);
  }

  void _cancelHoverDismiss() {
    _hoverDismissTimer?.cancel();
    _hoverDismissTimer = null;
  }

  void _scheduleHoverDismiss() {
    if (!_lookupOnHover) return;
    _hoverDismissTimer?.cancel();
    _hoverDismissTimer = Timer(const Duration(milliseconds: 250), () {
      _hoverDismissTimer = null;
      if (!mounted || _hoveringPopup) return;
      _dictionaryGeneration++;
      DictionaryLookupPopup.dismissActive();
      unawaited(_evaluateLookupScript('window.mangatanReader?.clearLookup();'));
    });
  }

  Map<dynamic, dynamic>? _firstMap(List<dynamic> arguments) {
    final first = arguments.firstOrNull;
    return first is Map ? first : null;
  }

  Future<void> _showDictionary(Map<dynamic, dynamic> data) async {
    final text = data['text']?.toString().trim() ?? '';
    if (text.isEmpty || !mounted) return;
    final hover = data['hover'] == true;
    if (hover) _cancelHoverDismiss();
    final lookupToken = data['lookupToken'] == null
        ? null
        : _javascriptNumber(data['lookupToken']).toInt();
    final lookupTokenLiteral = lookupToken?.toString() ?? 'null';
    final generation = ++_dictionaryGeneration;

    final box = _webViewKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final localAnchor = Rect.fromLTRB(
      _javascriptNumber(data['left'], fallback: box.size.width / 2),
      _javascriptNumber(data['top'], fallback: box.size.height / 2),
      _javascriptNumber(data['right'], fallback: box.size.width / 2),
      _javascriptNumber(data['bottom'], fallback: box.size.height / 2),
    );
    final anchor = Rect.fromPoints(
      box.localToGlobal(localAnchor.topLeft),
      box.localToGlobal(localAnchor.bottomRight),
    );
    final sentence = data['sentence']?.toString().trim();
    final prefetchedLookup = text == _prefetchedLookup?.text
        ? _prefetchedLookup
        : null;
    // Consume once. In particular, a failed presentation must be retryable.
    _prefetchedLookup = null;

    try {
      final handle = await DictionaryLookupPopup.show(
        context: context,
        anchor: anchor,
        text: text,
        prefetch: prefetchedLookup,
        session: _dictionarySession,
        placement: widget.layout.isVerticalWriting
            ? DictionaryPopupPlacement.leftOrRight
            : DictionaryPopupPlacement.aboveOrBelow,
        dismissOnOutsideTap: !hover,
        onHoverChanged: hover
            ? (hovered) {
                if (mounted && generation == _dictionaryGeneration) {
                  _handlePopupHover(hovered);
                }
              }
            : null,
        miningContext: _dictionaryMiningContext(
          sentence?.isNotEmpty == true ? sentence! : text,
        ),
        onMatchChanged: (length) {
          if (!mounted ||
              generation != _dictionaryGeneration ||
              lookupToken == null) {
            return;
          }
          final visibleLength = length < 1 ? 1 : length;
          unawaited(
            _evaluateLookupScript(
              'window.mangatanReader?.highlightMatch($visibleLength, $lookupTokenLiteral);',
            ),
          );
        },
      );
      if (!mounted || generation != _dictionaryGeneration) return;
      await handle?.dismissed;
    } catch (error) {
      debugPrint('Dictionary popup failed: ${error.runtimeType}');
    } finally {
      if (mounted && generation == _dictionaryGeneration) {
        _resetPopupHover();
        await _evaluateLookupScript(
          'window.mangatanReader?.clearLookup($lookupTokenLiteral);',
        );
      }
    }
  }

  Future<void> _evaluateLookupScript(String source) async {
    try {
      await _webView?.evaluateJavascript(source: source);
    } catch (error) {
      // The platform view can disappear during a chapter or layout change.
      debugPrint('Reader selection update failed: ${error.runtimeType}');
    }
  }

  MiningContext _dictionaryMiningContext(String sentence) => novelMiningContext(
    widget.chapter,
    sentence,
    chapterUri: widget.chapterUri,
    book: widget.book,
  );

  Future<void> _handleLink(String href) async {
    final trimmed = href.trim();
    if (trimmed.startsWith('#')) {
      await widget.controller.jumpToFragment(trimmed.substring(1));
      return;
    }

    final ref = Uri.tryParse(trimmed);
    if (ref == null) return;
    final absolute = widget.chapterUri?.resolveUri(ref) ?? ref;
    if (absolute.scheme == 'http' || absolute.scheme == 'https') {
      await launchUrl(absolute, mode: LaunchMode.externalApplication);
      return;
    }

    final parts = trimmed.split('#');
    final target = _resolveEpubPath(parts.first, _chapterHref);
    for (final epubChapter in widget.book?.chapters ?? const <EpubChapter>[]) {
      if (_normalizeEpubPath(epubChapter.href) == target) {
        widget.onChapterLinkRequested(epubChapter.path);
        return;
      }
    }
  }

  void _ready(ReaderBrowser controller) {
    if (_isReady) return;
    if (!mounted) return;
    if (controller != _webView) return;
    final previewRestore = _previewRestoreAfterReload;
    _previewRestoreAfterReload = null;
    _restoreAfterReload = null;
    _passageAfterReload = null;
    setState(() {
      _document!.markReady();
      _initialLocationPending = false;
    });
    widget.onReady?.call();
    if (previewRestore != null && widget.previewSpineIndex != null) {
      unawaited(
        widget.controller.restorePreviewPosition(
          spineIndex: widget.previewSpineIndex!,
          chapterIndex: previewRestore.chapterIndex,
          chapterProgress: previewRestore.chapterProgress,
        ),
      );
    }
  }

  Future<void> _verifyLoadedDocument(
    ReaderBrowser controller,
    EpubDocumentLoad documentIdentity,
  ) async {
    // A page can finish navigating while its fonts/images are still changing
    // layout. Only the DOM readiness signal may uncover a cold open; body text
    // alone would expose the document before its exact location is restored.
    // Renderable content remains a fallback for later settings reloads.
    await Future<void>.delayed(const Duration(milliseconds: 500));
    bool current() =>
        mounted &&
        controller == _webView &&
        documentIdentity == _document &&
        !_isReady;
    if (!current()) return;
    try {
      final readerReady = await controller.evaluateJavascript(
        source: 'Boolean(window.mangatanReader?.isReady?.());',
      );
      if (!current()) return;
      if (_javascriptBool(readerReady)) {
        _ready(controller);
        return;
      }
      final hasRenderableContent = await controller.evaluateJavascript(
        source: 'Boolean(window.mangatanReader && (document.body?.innerText?.trim()?.length || document.images?.length));',
      );
      if (!current()) return;
      if (_javascriptBool(hasRenderableContent)) {
        if (!_initialLocationPending) {
          setState(documentIdentity.markReady);
        }
      } else {
        _fail(
          _generation,
          'The novel reader did not initialize or the chapter is empty.',
        );
      }
    } catch (error) {
      if (current()) _fail(_generation, error.toString());
    }
  }

  void _fail(int generation, String message) {
    if (!mounted || generation != _generation) return;
    _generation++;
    _document?.dispose();
    _document = null;
    _detachBrowser();
    widget.onFailure(message);
  }

  @override
  Widget build(BuildContext context) {
    final documentIdentity = _document;
    if (_isPreparing || documentIdentity == null) {
      return ColoredBox(
        color: _color(widget.backgroundColor, const Color(0xFF292832)),
        child: const Center(child: CircularProgressIndicator()),
      );
    }

    // A revision query gives each settings reload a new platform-view identity
    // while the physical chapter remains at its canonical EPUB-relative path.
    final documentUri = _bundle!.documentUri(
      documentIdentity.file,
      revision: documentIdentity.revision,
    );
    return Stack(
      children: [
        ColoredBox(
          color: _color(widget.backgroundColor, const Color(0xFF292832)),
          child: MouseRegion(
            opaque: false,
            onHover: isDesktop
                ? (event) {
                    if (_isReady && _document == documentIdentity) {
                      widget.controller.forwardPointer(event.localPosition);
                    }
                  }
                : null,
            onExit: isDesktop ? (_) => _handlePointerExit() : null,
            child: SizedBox.expand(
              key: _webViewKey,
              child: Platform.isLinux
                  ? LinuxReaderView(
                      key: ValueKey(documentUri.toString()),
                      uri: documentUri,
                      onCreated: (browser) =>
                          _attach(browser, documentIdentity),
                      onFailure: (message) {
                        if (documentIdentity == _document) {
                          _fail(_generation, message);
                        }
                      },
                    )
                  : InAppWebView(
                      key: ValueKey(documentUri.toString()),
                      webViewEnvironment: webViewEnvironment,
                      initialUrlRequest: URLRequest(
                        url: WebUri(documentUri.toString()),
                      ),
                      initialSettings: InAppWebViewSettings(
                        transparentBackground: true,
                        underPageBackgroundColor: _color(
                          widget.backgroundColor,
                          const Color(0xFF292832),
                        ),
                        supportZoom: false,
                        horizontalScrollBarEnabled: false,
                        verticalScrollBarEnabled:
                            !widget.layout.usesHorizontalScroll,
                        disableHorizontalScroll:
                            !widget.layout.usesHorizontalScroll,
                        disableVerticalScroll:
                            widget.layout.usesHorizontalScroll,
                        isInspectable: kDebugMode,
                        allowFileAccessFromFileURLs:
                            !Platform.isWindows && widget.book != null,
                        allowUniversalAccessFromFileURLs: false,
                      ),
                      onWebViewCreated: (controller) {
                        _attach(
                          ReaderBrowser(
                            (source) =>
                                controller.evaluateJavascript(source: source),
                            (name, callback) => controller.addJavaScriptHandler(
                              handlerName: name,
                              callback: callback,
                            ),
                          ),
                          documentIdentity,
                        );
                      },
                      onLoadStop: (controller, url) {
                        if (documentIdentity != _document) return;
                        final loaded = url == null
                            ? null
                            : Uri.tryParse(url.toString());
                        if (loaded == null ||
                            !_sameReaderDocument(loaded, documentUri)) {
                          return;
                        }
                        final browser = _webView;
                        if (browser != null) {
                          unawaited(
                            _verifyLoadedDocument(browser, documentIdentity),
                          );
                        }
                      },
                      onReceivedError: (_, request, error) {
                        if (request.isForMainFrame != false &&
                            documentIdentity == _document) {
                          _fail(
                            _generation,
                            'WebView error: ${error.description}',
                          );
                        }
                      },
                      onReceivedHttpError: (_, request, response) {
                        if (request.isForMainFrame != false &&
                            documentIdentity == _document) {
                          _fail(
                            _generation,
                            'WebView HTTP error ${response.statusCode ?? ''}: ${response.reasonPhrase ?? ''}',
                          );
                        }
                      },
                      onRenderProcessGone: (_, _) {
                        if (documentIdentity == _document) {
                          _fail(
                            _generation,
                            'The novel WebView renderer exited.',
                          );
                        }
                      },
                      shouldOverrideUrlLoading: (_, navigationAction) async {
                        final url = navigationAction.request.url;
                        if (url == null) return NavigationActionPolicy.CANCEL;
                        final uri = Uri.tryParse(url.toString());
                        if (uri != null &&
                            _sameReaderDocument(uri, documentUri)) {
                          // WebView2 describes a cancelled initial navigation as a
                          // stopped connection. Permit only this generated chapter
                          // document; EPUB links still use the JS bridge.
                          return NavigationActionPolicy.ALLOW;
                        }
                        if (uri != null &&
                            (uri.scheme == 'http' || uri.scheme == 'https')) {
                          await launchUrl(
                            uri,
                            mode: LaunchMode.externalApplication,
                          );
                        }
                        // EPUB links are handled by the DOM bridge. Never let a link
                        // replace the controlled reader document with a blank page.
                        return NavigationActionPolicy.CANCEL;
                      },
                    ),
            ),
          ),
        ),
        if (_initialLocationPending)
          Positioned.fill(
            child: AbsorbPointer(
              child: ColoredBox(
                color: _color(widget.backgroundColor, const Color(0xFF292832)),
                child: const Center(child: CircularProgressIndicator()),
              ),
            ),
          )
        else if (!_isReady)
          const Positioned.fill(
            child: IgnorePointer(
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
      ],
    );
  }
}

class _EpubRenderBundle {
  _EpubRenderBundle._(this.root, this._resourceUrls, this._assetServer);

  final Directory root;
  final Map<String, String> _resourceUrls;
  final EpubReaderAssetServer? _assetServer;

  static Future<_EpubRenderBundle> create({
    EpubNovel? book,
    required String? chapterHref,
  }) async {
    final temporary = await getTemporaryDirectory();
    final base = await Directory(p.join(temporary.path, 'mangatan-epub-reader'))
        .create(recursive: true);
    final root = await base.createTemp('book-');
    final resources = <EpubResource>[...?book?.images, ...?book?.stylesheets];
    final urls = <String, String>{};

    try {
      for (final resource in resources) {
        final relative = _safeArchivePath(resource.name);
        if (relative == null || urls.containsKey(_resourceKey(resource))) {
          continue;
        }
        final target = File(p.joinAll([root.path, ...relative.split('/')]));
        await target.parent.create(recursive: true);
        await target.writeAsBytes(
          _resourceBytesForReader(resource),
          flush: false,
        );
        urls[_resourceKey(resource)] = _relativeUrl(relative, chapterHref);
      }
      final assetServer = Platform.isWindows || Platform.isLinux
          ? await EpubReaderAssetServer.start(root)
          : null;
      return _EpubRenderBundle._(root, urls, assetServer);
    } catch (_) {
      try {
        await root.delete(recursive: true);
      } catch (_) {
        // Best effort cleanup of a partially materialized private session.
      }
      rethrow;
    }
  }

  String? relativeUrlFor(EpubResource resource) =>
      _resourceUrls[_resourceKey(resource)];

  final _fontUrls = <String, Future<String?>>{};

  /// Copies the selected imported font into the session so the WebView can
  /// load it through the same origin. Concurrent settings changes share the
  /// copy but each document uses the URL of its own selected font.
  Future<String?> prepareCustomFont(String? key, String? chapterHref) async {
    if (key == null) return null;
    final loading = _fontUrls.putIfAbsent(
      key,
      () => _copyFont(key, chapterHref),
    );
    String? url;
    try {
      url = await loading;
      return url;
    } finally {
      if (url == null && identical(_fontUrls[key], loading)) {
        _fontUrls.remove(key);
      }
    }
  }

  Future<String?> _copyFont(String key, String? chapterHref) async {
    final source = await novelCustomFontFile(key);
    if (source == null) return null;
    final extension = p.extension(source.path).toLowerCase();
    final relative =
        'mangatan-fonts/${novelCustomFontFamilyName(p.basename(source.path))}'
        '$extension';
    final target = File(p.joinAll([root.path, ...relative.split('/')]));
    await target.parent.create(recursive: true);
    await source.copy(target.path);
    return _relativeUrl(relative, chapterHref);
  }

  Uri documentUri(File document, {required int revision}) {
    final query = {'mangatan-reader-revision': '$revision'};
    return _assetServer?.uriFor(document, queryParameters: query) ??
        Uri.file(document.path).replace(queryParameters: query);
  }

  Future<File> writeDocument(String document, {required int revision}) async {
    final href = renderedEpubDocumentHref(document, revision);
    final target = File(p.joinAll([root.path, ...href.split('/')]));
    await target.parent.create(recursive: true);
    await target.writeAsString(document, flush: false);
    return target;
  }

  Future<void> dispose() async {
    await _assetServer?.close();
    if (await root.exists()) await root.delete(recursive: true);
  }
}

/// Returns the file-session path for a generated reader document.
///
/// Loading the shell with the source `.xhtml` suffix makes WebView2 parse it
/// as strict XML. A sibling `.html` path keeps the source directory as the
/// relative base while forcing HTML5 parsing.
@visibleForTesting
String renderedEpubDocumentHref(String document, int revision) {
  final sourceHref =
      _safeArchivePath(_documentHrefFromDocument(document)) ?? 'reader.xhtml';
  final sourceDirectory = p.posix.dirname(sourceHref);
  final fileName = '.mangatan-reader-$revision.html';
  return sourceDirectory == '.'
      ? fileName
      : p.posix.join(sourceDirectory, fileName);
}

/// Builds a script-sanitized, resource-aware reader document.
///
/// Tests use the default data-URL fallback. The live reader passes a resource
/// resolver and therefore writes no large binary payload into the HTML string.
@visibleForTesting
String buildTtsuEpubDocument({
  required String html,
  EpubNovel? book,
  required String title,
  required String backgroundColor,
  required String textColor,
  required double fontSize,
  required double lineHeight,
  required double padding,
  required String textAlign,
  required double initialProgress,
  ({int paragraph, int offset})? initialPassage,
  int? initialChapterIndex,
  double? initialChapterProgress,
  int? initialSpineIndex,
  required bool tapToScroll,
  double paragraphSpacing = 0,
  EpubReadingLayout layout = EpubReadingLayout.horizontalContinuous,
  DictionaryLookupTrigger lookupTrigger = DictionaryLookupTrigger.leftClick,
  bool additionalLeftClick = false,
  bool lookupOnHover = false,
  String? chapterHref,
  String? Function(EpubResource resource)? resourceUrlFor,
  String? customFontUrl,
  Uri? chapterUri,
  bool enableHighlights = false,
  bool hideReadings = false,
}) {
  final document = html_parser.parse(html);
  _sanitizeEpubDocument(document);
  if (book != null) {
    _rewriteEpubResourceUrls(
      document,
      book.images,
      chapterHref: chapterHref,
      resourceUrlFor: resourceUrlFor,
    );
  } else {
    // Extension and offline chapters have no archive origin. Never resolve
    // their relative image paths against the reader's temporary directory.
    for (final image in document.querySelectorAll('img')) {
      final key = novelImageSource(image);
      image.attributes.remove('srcset');
      image.attributes.remove('src');
      if (key == null) continue;
      final ref = Uri.tryParse(key);
      if (ref == null) continue;
      final uri = chapterUri?.resolveUri(ref) ?? ref;
      if ((uri.scheme == 'data' && key.startsWith('data:image/')) ||
          ((uri.scheme == 'https' || uri.scheme == 'http') &&
              uri.host.isNotEmpty &&
              uri.userInfo.isEmpty)) {
        image.attributes['src'] = uri.toString();
        image.attributes['data-novel-image'] = uri.scheme == 'data' ? '' : key;
      }
    }
  }
  _markFullPageMediaCandidates(document);
  if (layout.isVerticalWriting) {
    _orientVerticalPunctuation(document.body);
  }

  final content = document.body?.innerHtml ?? html;
  final links = _preservedStylesheetLinks(
    document,
    book?.stylesheets ?? const [],
    chapterHref,
    resourceUrlFor,
  );
  final safeTitle = const HtmlEscape().convert(title);
  final background = _safeCssColor(backgroundColor, '#292832');
  final foreground = _safeCssColor(textColor, '#ffffff');
  final align = const {'left', 'right', 'center', 'justify'}.contains(textAlign)
      ? textAlign
      : 'left';
  final progress = initialProgress.clamp(0.0, 1.0);
  final initialChapterIndexValue = initialChapterIndex?.toString() ?? 'null';
  final initialChapterProgressValue = initialChapterProgress == null
      ? 'null'
      : initialChapterProgress.clamp(0.0, 1.0).toString();
  final initialSpineIndexValue = initialSpineIndex?.toString() ?? 'null';
  final tapZones = tapToScroll ? 'true' : 'false';
  final safeParagraphSpacing = paragraphSpacing
      .clamp(0.0, 2.0)
      .toStringAsFixed(2);
  final documentHref = (_safeArchivePath(chapterHref ?? '') ?? 'reader.xhtml')
      .split('/')
      .map(Uri.encodeComponent)
      .join('/');
  final layoutValue = layout.documentValue;
  final pageMode = layout.isPaged;
  final verticalWriting = layout.isVerticalWriting;
  final lookupTriggerValue = jsonEncode(lookupTrigger.name);
  final additionalLeftClickValue = additionalLeftClick ? 'true' : 'false';
  final lookupOnHoverValue = lookupOnHover ? 'true' : 'false';
  final pageGap = (padding * 2).toStringAsFixed(1);
  // The URL is built from a sanitized family name and percent-encoded path
  // segments, so it cannot break out of the quoted CSS string.
  final customFontFace = customFontUrl == null
      ? ''
      : '@font-face { font-family: "MangatanReaderCustom"; '
            'src: url("$customFontUrl"); font-display: block; }';
  final customFontFirst = customFontUrl == null
      ? ''
      : '"MangatanReaderCustom", ';

  return '''<!doctype html>
<html lang="ja" data-mangatan-reader-href="$documentHref" data-mangatan-reader-layout="$layoutValue">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
  <title>$safeTitle</title>
  $links
  <style>
    $customFontFace
    :root {
      color-scheme: light dark;
      --reader-bg: $background;
      --reader-fg: $foreground;
      --reader-padding: ${padding}vh;
      --reader-page-gap: ${pageGap}vh;
    }
    html, body {
      margin: 0;
      min-height: 100%;
      background: var(--reader-bg) !important;
      color: var(--reader-fg) !important;
    }
    html { overflow-x: hidden; scroll-behavior: auto; }
    body {
      box-sizing: border-box;
      padding: var(--reader-padding);
      font-family: $customFontFirst"Yu Mincho", "Noto Serif CJK JP", "Meiryo", serif !important;
      font-size: ${fontSize}px !important;
      line-height: $lineHeight !important;
      text-align: $align !important;
      overflow-wrap: anywhere;
      -webkit-text-size-adjust: 100%;
      user-select: text;
    }
    #reader-content {
      /* Pixels, never rem: publisher CSS may set the root font size, and
         some Japanese EPUBs set html { font-size: 0 }. A root-relative
         width then became 0,
         the text column shrank to its narrowest, and with
         overflow-wrap: anywhere that is one character per line. */
      max-width: 1152px;
      min-height: calc(100vh - ${padding * 2}vh);
      margin: 0 auto;
      color: inherit !important;
    }
    #reader-content::selection,
    #reader-content *::selection {
      color: inherit;
      background: rgba(138, 180, 248, .62);
    }
    ::highlight(hoshi-selection) {
      color: inherit;
      background: rgba(160, 160, 160, .4) !important;
    }
    #reader-content p {
      margin-block-start: 0 !important;
      margin-block-end: ${safeParagraphSpacing}em !important;
    }
    #reader-content ruby { ruby-position: over; }
    #reader-content rt { font-size: 0.55em; user-select: none; }
    ${hideReadings ? '#reader-content rt, #reader-content rp, #reader-content rtc { display: none !important; }' : ''}
    #reader-content img[data-novel-image] { cursor: zoom-in; }
    ::highlight(reader-passage) { background: rgba(255, 190, 50, .55); }
    ::highlight(reader-speech) { background: rgba(96, 165, 250, .4); }
    #reader-content img, #reader-content svg {
      display: block;
      max-width: 100%;
      height: auto;
      margin: 1em auto;
      break-inside: avoid;
      -webkit-column-break-inside: avoid;
      object-fit: contain;
    }
    #reader-content table { max-width: 100%; border-collapse: collapse; overflow-wrap: normal; break-inside: avoid; }
    #reader-content td, #reader-content th { border: 1px solid rgba(127,127,127,.45); padding: .4em; }
    #reader-content a { color: #64a8ff; cursor: pointer; }
    #reader-content [hidden] { display: block !important; }
    #reader-content .mangatan-hidden-style { display: initial !important; visibility: visible !important; opacity: 1 !important; }
    #reader-content .mangatan-logical-marker {
      display: block;
      width: 0;
      height: 0;
      overflow: hidden;
    }

    /* Use an explicit viewport instead of document.body. WebView2 and
       WKWebView disagree about which document node accepts programmatic
       page offsets, while an overflow container behaves consistently. */
    html[data-mangatan-reader-layout="horizontal-pages"],
    html[data-mangatan-reader-layout="horizontal-pages"] body,
    html[data-mangatan-reader-layout="vertical-pages"],
    html[data-mangatan-reader-layout="vertical-pages"] body,
    html[data-mangatan-reader-layout="vertical-scroll"],
    html[data-mangatan-reader-layout="vertical-scroll"] body {
      height: 100vh !important;
      width: 100vw !important;
      min-height: 0 !important;
      overflow: hidden !important;
    }
    html[data-mangatan-reader-layout="horizontal-pages"] body,
    html[data-mangatan-reader-layout="vertical-pages"] body,
    html[data-mangatan-reader-layout="vertical-scroll"] body {
      padding: 0 !important;
      box-sizing: border-box !important;
    }
    html[data-mangatan-reader-layout="horizontal-pages"] #reader-content,
    html[data-mangatan-reader-layout="vertical-pages"] #reader-content,
    html[data-mangatan-reader-layout="vertical-scroll"] #reader-content {
      width: 100vw !important;
      height: 100vh !important;
      min-height: 0 !important;
      max-width: none !important;
      margin: 0 !important;
      padding: var(--reader-padding) !important;
      box-sizing: border-box !important;
      column-fill: auto !important;
      overflow: auto !important;
      overscroll-behavior: contain;
      scrollbar-width: none;
    }
    html[data-mangatan-reader-layout="horizontal-pages"] #reader-content::-webkit-scrollbar,
    html[data-mangatan-reader-layout="vertical-pages"] #reader-content::-webkit-scrollbar,
    html[data-mangatan-reader-layout="vertical-scroll"] #reader-content::-webkit-scrollbar {
      display: none;
    }
    html[data-mangatan-reader-layout="horizontal-pages"] #reader-content *,
    html[data-mangatan-reader-layout="vertical-pages"] #reader-content *,
    html[data-mangatan-reader-layout="vertical-scroll"] #reader-content * {
      column-count: auto !important;
      -webkit-column-count: auto !important;
    }
    html[data-mangatan-reader-layout="horizontal-pages"] #reader-content {
      column-width: calc(100vw - ${padding * 2}vh) !important;
      column-gap: ${padding * 2}vh !important;
    }
    html[data-mangatan-reader-layout="horizontal-pages"] .mangatan-logical-section,
    html[data-mangatan-reader-layout="vertical-pages"] .mangatan-logical-section {
      break-after: column;
      -webkit-column-break-after: always;
    }
    html[data-mangatan-reader-layout="horizontal-pages"] .mangatan-logical-section:not(:first-child),
    html[data-mangatan-reader-layout="vertical-pages"] .mangatan-logical-section:not(:first-child) {
      break-before: column;
      -webkit-column-break-before: always;
    }
    html[data-mangatan-reader-layout="horizontal-pages"] #reader-content p,
    html[data-mangatan-reader-layout="vertical-pages"] #reader-content p {
      break-inside: avoid;
      -webkit-column-break-inside: avoid;
    }
    html[data-mangatan-reader-layout="horizontal-pages"] .mangatan-full-page-media,
    html[data-mangatan-reader-layout="vertical-pages"] .mangatan-full-page-media {
      display: flex !important;
      align-items: center !important;
      justify-content: center !important;
      box-sizing: border-box !important;
      width: calc(100vw - ${padding * 2}vh) !important;
      height: calc(100vh - ${padding * 2}vh) !important;
      max-height: none !important;
      margin: 0 !important;
      padding: 0 !important;
      overflow: hidden !important;
      break-before: column !important;
      break-after: column !important;
      break-inside: avoid !important;
      -webkit-column-break-before: always !important;
      -webkit-column-break-after: always !important;
      -webkit-column-break-inside: avoid !important;
    }
    html[data-mangatan-reader-layout="horizontal-pages"] .mangatan-full-page-media img,
    html[data-mangatan-reader-layout="horizontal-pages"] .mangatan-full-page-media svg,
    html[data-mangatan-reader-layout="vertical-pages"] .mangatan-full-page-media img,
    html[data-mangatan-reader-layout="vertical-pages"] .mangatan-full-page-media svg {
      width: 100% !important;
      height: 100% !important;
      max-width: 100% !important;
      max-height: 100% !important;
      margin: auto !important;
      padding: 0 !important;
      object-fit: contain !important;
    }
    html[data-mangatan-reader-layout="horizontal-pages"] .mangatan-full-page-media-wrapper,
    html[data-mangatan-reader-layout="vertical-pages"] .mangatan-full-page-media-wrapper {
      display: flex !important;
      align-items: center !important;
      justify-content: center !important;
      box-sizing: border-box !important;
      width: 100% !important;
      height: 100% !important;
      max-width: none !important;
      max-height: none !important;
      margin: 0 !important;
      padding: 0 !important;
      overflow: visible !important;
      float: none !important;
      transform: none !important;
    }
    html[data-mangatan-reader-layout="vertical-pages"] #reader-content {
      writing-mode: vertical-rl !important;
      text-orientation: mixed;
      column-width: calc(100vh - ${padding * 2}vh) !important;
      /* Column width + gap must equal one physical viewport. Any mismatch
         accumulates on every page and eventually seeks into blank columns. */
      column-gap: ${padding * 2}vh !important;
    }
    html[data-mangatan-reader-layout="vertical-pages"] #reader-content img,
    html[data-mangatan-reader-layout="vertical-pages"] #reader-content svg,
    html[data-mangatan-reader-layout="vertical-scroll"] #reader-content img,
    html[data-mangatan-reader-layout="vertical-scroll"] #reader-content svg {
      max-width: calc(100vw - ${padding * 2}vh);
      max-height: calc(100vh - ${padding * 2}vh - ${fontSize}px);
      margin: 0 auto !important;
    }
    html[data-mangatan-reader-layout="vertical-scroll"] #reader-content {
      writing-mode: vertical-rl !important;
      text-orientation: mixed;
      overflow-x: auto !important;
      overflow-y: hidden !important;
      column-width: auto !important;
      column-gap: normal !important;
    }
    #reader-content .mangatan-vertical-punctuation {
      -webkit-text-orientation: sideways !important;
      text-orientation: sideways !important;
    }
    html[data-mangatan-reader-layout="horizontal-scroll"] .mangatan-logical-target {
      min-height: 100vh;
    }
    /* Publisher blocks sized to the window, such as a vertical-text page
       wrapper, would overflow the centred column to the right. */
    html[data-mangatan-reader-layout="horizontal-scroll"] #reader-content * {
      max-width: 100% !important;
    }
    /* Inside a vertical block, a picture's container shrinks to the picture,
       so a percentage cannot cap it: use the column's own width. */
    html[data-mangatan-reader-layout="horizontal-scroll"] #reader-content .mangatan-orthogonal-fit :is(img, svg) {
      width: auto !important;
      height: auto !important;
      max-width: min(1152px, calc(100vw - 2 * var(--reader-padding))) !important;
      max-height: 100vh !important;
      object-fit: contain;
    }
    html[data-mangatan-reader-layout="vertical-scroll"] .mangatan-logical-target {
      min-width: 100vw;
    }
    #dictionary-action {
      position: fixed; z-index: 2147483647; display: none; transform: translate(-50%, -100%);
      border-radius: 18px; padding: 2px; color: white; background: #1769c2;
    }
    #dictionary-action button {
      border: 0; border-radius: 16px; padding: 8px 12px; color: inherit; background: transparent;
      font: 600 13px system-ui, sans-serif; box-shadow: 0 4px 16px rgba(0,0,0,.35); cursor: pointer;
    }
  </style>
</head>
<body>
  <main id="reader-content">$content</main>
  <div id="dictionary-action">
    <button type="button">Dictionary</button>
    ${enableHighlights ? '<button type="button" data-highlight>Highlight</button>' : ''}
  </div>
  <script>
    ${Platform.isLinux ? LinuxReaderView.pointerCancellationScript : ''}
    (() => {
      const initialProgress = $progress;
      const initialPassage = ${initialPassage == null ? 'null' : jsonEncode([initialPassage.paragraph, initialPassage.offset])};
      const initialChapterIndex = $initialChapterIndexValue;
      const initialChapterProgress = $initialChapterProgressValue;
      const initialSpineIndex = $initialSpineIndexValue;
      const tapZones = $tapZones;
      const pageMode = $pageMode;
      const verticalWriting = $verticalWriting;
      const continuousVertical = verticalWriting && !pageMode;
      const lookupTrigger = $lookupTriggerValue;
      const additionalLeftClick = $additionalLeftClickValue;
      const lookupOnHover = $lookupOnHoverValue;
      // WebKit reports a synthesized tap click as a mouse click. Remember
      // the original pointer so desktop trigger settings do not block taps.
      let tapOrigin = false;
      const leftClickLookupEnabled = (event) =>
        tapOrigin || event.pointerType === 'touch' || event.pointerType === 'pen' ||
        lookupTrigger === 'leftClick' ||
        (additionalLeftClick &&
          (!event.pointerType || event.pointerType === 'mouse'));
      const content = document.getElementById('reader-content');
      const action = document.getElementById('dictionary-action');
      let progressFrame = 0;
      let resizeTimer = 0;
      let settledFraction = initialProgress;
      let visibleMediaPage = null;
      let selected = null;
      let ready = false;
      let activeLookup = null;
      let nextLookupToken = 0;
      let prefetchTimer = 0;
      let lastPrefetchedText = '';
      let lookupHighlight = false;
      let lastPointerX = null;
      let lastPointerY = null;
      let shiftLookupActive = false;
      let middleLookupActive = false;
      let lastHeldLookupKey = null;
      let hoverMissReported = false;
      let popupHovered = false;
      let nextTextNodeId = 0;
      const textNodeIds = new WeakMap();
      let measuredPageMax = null;

      const call = (name, payload) => {
        if (window.webkit?.messageHandlers?.mangatanReader) {
          window.webkit.messageHandlers.mangatanReader.postMessage(JSON.stringify([name, payload]));
        } else if (window.flutter_inappwebview?.callHandler) {
          window.flutter_inappwebview.callHandler(name, payload);
        }
      };
      const scrollElement = () => (pageMode || continuousVertical)
        ? content
        : (document.scrollingElement || document.documentElement || document.body);
      // Horizontal continuous text scrolls only down. Publisher blocks can
      // still overflow the page sideways, and overflow-x: hidden does not
      // stop scripts from scrolling there, so undo any sideways scroll.
      // A vertical-text block inside horizontal text is an orthogonal flow
      // root. With an automatic width, Chromium sizes it, and resolves the
      // percentages inside it, against the whole window instead of the text
      // column: a page wrapper centring its picture on a width: 100% strut
      // then puts the picture beside the column once the window is wider
      // than it. A definite column width keeps that layout inside it.
      const fitOrthogonalBlocks = () => {
        if (verticalWriting) return;
        for (const element of content.querySelectorAll('*')) {
          const style = getComputedStyle(element);
          if (!style.writingMode.startsWith('vertical')) continue;
          if (style.display !== 'block' && style.display !== 'flow-root') continue;
          const parent = element.parentElement;
          if (!parent || getComputedStyle(parent).writingMode.startsWith('vertical')) continue;
          const specified = element.computedStyleMap?.().get('width');
          if (!specified || String(specified) !== 'auto') continue;
          element.style.setProperty('width', '100%', 'important');
          element.classList.add('mangatan-orthogonal-fit');
        }
      };
      const keepHorizontalFlowCentred = () => {
        if (pageMode || verticalWriting) return;
        const root = scrollElement();
        if (root.scrollLeft) root.scrollLeft = 0;
      };
      const continuousVerticalContext = () => {
        const max = Math.max(0, content.scrollWidth - content.clientWidth);
        return {
          root: content,
          axis: 'x',
          pageSize: content.clientWidth,
          max,
          offset: Math.min(max, Math.abs(content.scrollLeft)),
        };
      };
      const rawPageContext = () => {
        const root = content;
        const xMax = Math.max(0, root.scrollWidth - root.clientWidth);
        const yMax = Math.max(0, root.scrollHeight - root.clientHeight);
        // Chromium/WebView2 lays out this vertical multicolumn flow on the Y
        // axis. Incidental X overflow from a cover or publisher stylesheet is
        // not a page axis and must never win this choice.
        const axis = verticalWriting
          ? 'y'
          : (xMax > 0 ? 'x' : 'y');
        const pageSize = axis === 'x' ? root.clientWidth : root.clientHeight;
        const max = axis === 'x' ? xMax : yMax;
        const offset = axis === 'x'
          ? Math.min(max, Math.abs(root.scrollLeft))
          : Math.min(max, root.scrollTop);
        return { root, axis, pageSize, max, offset };
      };
      const pageContext = () => {
        const raw = rawPageContext();
        const max = measuredPageMax == null
          ? raw.max
          : Math.min(raw.max, measuredPageMax);
        return { ...raw, max, offset: Math.min(max, raw.offset) };
      };
      const setPageOffset = (context, value) => {
        const target = Math.max(0, Math.min(context.max, Number(value) || 0));
        if (context.axis === 'y') {
          context.root.scrollTop = target;
          return Math.min(context.max, context.root.scrollTop);
        }
        if (verticalWriting) {
          // Chromium uses negative scrollLeft for vertical-rl while WebKit can
          // expose a positive model. Try the authored direction first, then
          // fall back and always report the observed value.
          context.root.scrollLeft = -target;
          if (Math.abs(Math.abs(context.root.scrollLeft) - target) > 1) {
            context.root.scrollLeft = target;
          }
          return Math.min(context.max, Math.abs(context.root.scrollLeft));
        }
        context.root.scrollLeft = target;
        return Math.min(context.max, context.root.scrollLeft);
      };
      const alignToPage = (context, anchor) => {
        if (context.pageSize <= 0) return 0;
        return Math.min(
          context.max,
          Math.floor(Math.max(0, anchor) / context.pageSize) * context.pageSize,
        );
      };
      const measureLastContentPage = () => {
        if (!pageMode) return 0;
        const context = rawPageContext();
        if (context.pageSize <= 0 || context.max <= 0) return 0;
        let lastEnd = 0;
        const includeRect = (rect) => {
          if (!rect || rect.width <= 0 || rect.height <= 0) return;
          const end = context.axis === 'y'
            ? rect.bottom + context.offset
            : rect.right + context.offset;
          if (Number.isFinite(end)) lastEnd = Math.max(lastEnd, end);
        };
        const textWalker = document.createTreeWalker(
          content,
          NodeFilter.SHOW_TEXT,
          {
            acceptNode: (node) => (node.textContent || '').trim()
              ? NodeFilter.FILTER_ACCEPT
              : NodeFilter.FILTER_REJECT,
          },
        );
        // Start at the end so a normal last page settles in a single range.
        const range = document.createRange();
        for (let node = textWalker.lastChild(); node; node = textWalker.previousNode()) {
          range.selectNodeContents(node);
          for (const rect of range.getClientRects()) includeRect(rect);
          if (lastEnd > context.max && alignToPage(context, lastEnd - 1) === context.max) {
            return context.max;
          }
        }
        for (const element of content.querySelectorAll(
          'img, svg, video, canvas, table, hr',
        )) {
          for (const rect of element.getClientRects()) includeRect(rect);
        }
        if (lastEnd <= 0) return 0;
        const lastPage = Math.floor(
          Math.max(0, lastEnd - 1) / context.pageSize,
        ) * context.pageSize;
        return Math.min(context.max, lastPage);
      };
      const calculateProgress = () => {
        if (continuousVertical) {
          const context = continuousVerticalContext();
          return context.max > 0 ? context.offset / context.max : 0;
        }
        if (!pageMode) {
          const root = scrollElement();
          const max = Math.max(0, root.scrollHeight - window.innerHeight);
          return max > 0 ? (root.scrollTop || window.scrollY || 0) / max : 0;
        }
        const context = pageContext();
        return context.max > 0 ? context.offset / context.max : 0;
      };
      const readerLocationContext = () => {
        if (pageMode) return pageContext();
        if (continuousVertical) return continuousVerticalContext();
        const root = scrollElement();
        const max = Math.max(0, root.scrollHeight - window.innerHeight);
        return {
          root,
          axis: 'y',
          pageSize: window.innerHeight,
          max,
          offset: root.scrollTop || window.scrollY || 0,
        };
      };
      const sectionStart = (section, context) => {
        const rect = section.getBoundingClientRect();
        if (context.axis === 'y') return rect.top + context.offset;
        if (verticalWriting) {
          return window.innerWidth - rect.right + context.offset;
        }
        return rect.left + context.offset;
      };
      // The chapter DOM is fixed for the lifetime of a reader document.
      // Keep its section lists out of the per-frame scroll path.
      const epubSections = Array.from(
        content.querySelectorAll('section[data-mangatan-chapter-index]'),
      );
      const allEpubSections = Array.from(
        content.querySelectorAll('section[data-mangatan-spine-index]'),
      );
      const navigationSections = Array.from(
        content.querySelectorAll(
          'section[data-mangatan-navigation="true"]',
        ),
      );
      const logicalSections = Array.from(
        content.querySelectorAll('article[data-mangatan-navigation-spine]'),
      );
      const sectionMarkers = new Map();
      for (const article of logicalSections) {
        const first = article.querySelector('section[data-mangatan-spine-index]');
        const marker = article.querySelector('.mangatan-logical-marker');
        if (first && marker) sectionMarkers.set(first, marker);
      }
      // Navigation lands on the article marker, before the chapter rule.
      // A paged viewport also stops before its padding. Use that same start
      // when saving progress or looking for the next chapter.
      const chapterStart = (section, context) => {
        if (section === allEpubSections[0]) return 0;
        const marker = sectionMarkers.get(section) || section;
        const start = sectionStart(marker, context);
        return pageMode ? alignToPage(context, start) : start;
      };
      const countBefore = (items, before) => {
        let low = 0, high = items.length;
        while (low < high) {
          const mid = Math.floor((low + high) / 2);
          if (before(items[mid])) low = mid + 1;
          else high = mid;
        }
        return low;
      };
      const currentSectionIndex = (sections, context) => Math.max(0,
        countBefore(sections, section => chapterStart(section, context) <= context.offset + 1) - 1,
      );
      const chapterBounds = (index, context) => {
        const start = chapterStart(epubSections[index], context);
        const end = index + 1 < epubSections.length
          ? chapterStart(epubSections[index + 1], context)
          : Math.max(start + 1, context.max + context.pageSize);
        return { start, end };
      };
      const clearLogicalTarget = () => {
        for (const section of logicalSections) {
          section.classList.remove('mangatan-logical-target');
        }
      };
      const chimahonCountChars = (text) => Array.from(
        String(text || '').replace(
          /[^0-9A-Za-z○◯々-〇〻ぁ-ゖゝ-ゞァ-ヺー０-９Ａ-Ｚａ-ｚｦ-ﾝ${r'\p'}{Radical}${r'\p'}{Unified_Ideograph}${r'\p'}{Script=Hangul}]+/gimu,
          '',
        ),
      ).length;
      const chimahonTextWalker = (section) => document.createTreeWalker(
        section,
        NodeFilter.SHOW_TEXT,
        {
          acceptNode: (node) => node.parentElement?.closest?.('rt, rp')
            ? NodeFilter.FILTER_REJECT
            : NodeFilter.FILTER_ACCEPT,
        },
      );
      // Measure the active chapter once per layout. Store text ends relative
      // to the section so a scroll needs only its current rectangle. Reading
      // order and physical order can differ around floats and ruby.
      let measuredChapter = null;
      const chimahonContinuousProgress = (section) => {
        const bounds = section.getBoundingClientRect();
        if (measuredChapter?.section !== section ||
            measuredChapter.width !== bounds.width ||
            measuredChapter.height !== bounds.height) {
          measuredChapter = measureChapter(section, bounds);
        }
        const { ends, total } = measuredChapter;
        const edge = verticalWriting ? bounds.right - window.innerWidth : -bounds.top;
        const count = countBefore(ends, run => run.end < edge);
        const explored = count ? ends[count - 1].cumulative : 0;
        return { explored, progress: total > 0 ? explored / total : 0 };
      };
      const measureChapter = (section, bounds) => {
        const walker = chimahonTextWalker(section);
        const range = document.createRange();
        const ends = [];
        let node;
        while ((node = walker.nextNode())) {
          const length = chimahonCountChars(node.textContent);
          if (!length) continue;
          range.selectNodeContents(node);
          const rect = range.getBoundingClientRect();
          const end = verticalWriting ? bounds.right - rect.left : rect.bottom - bounds.top;
          ends.push({ end, length });
        }
        ends.sort((a, b) => a.end - b.end);
        let total = 0;
        for (const run of ends) {
          total += run.length;
          run.cumulative = total;
        }
        return { section, width: bounds.width, height: bounds.height, ends, total };
      };
      const jumpToChimahonProgress = (section, progress) => {
        const p = Math.max(0, Math.min(1, Number(progress) || 0));
        const walker = chimahonTextWalker(section);
        let total = 0;
        let node;
        while ((node = walker.nextNode())) {
          total += chimahonCountChars(node.textContent);
        }
        if (total <= 0) return jumpToFragment(section.id);
        const targetCount = Math.ceil(total * p);
        let running = 0;
        let targetNode = null;
        walker.currentNode = section;
        while ((node = walker.nextNode())) {
          running += chimahonCountChars(node.textContent);
          targetNode = node;
          if (running > targetCount) break;
        }
        const element = targetNode?.parentElement || section;
        element.scrollIntoView({
          block: p >= .999999 ? 'end' : 'start',
          // Horizontal text flows down the page: its inline axis must never
          // scroll, or the column slides sideways off its centre.
          inline: verticalWriting ? 'start' : 'nearest',
          behavior: 'auto',
        });
        keepHorizontalFlowCentred();
        queueReport();
        return true;
      };
      const locationMetrics = () => {
        const context = readerLocationContext();
        const sections = epubSections;
        const allSections = allEpubSections;
        if (!sections.length) {
          return {
            chapterIndex: 0,
            chapterProgress: calculateProgress(),
            characterCount: 0,
            spineIndex: 0,
          };
        }
        const index = currentSectionIndex(sections, context);
        const section = sections[index];
        const { start, end } = chapterBounds(index, context);
        const geometricProgress = Math.max(
          0,
          Math.min(1, (context.offset - start) / Math.max(1, end - start)),
        );
        const continuousProgress = !pageMode
          ? chimahonContinuousProgress(section)
          : null;
        const chapterProgress = continuousProgress?.progress ?? geometricProgress;
        const characterStart = Number(
          section.dataset.mangatanCharacterStart || 0,
        );
        const characterLength = Number(
          section.dataset.mangatanCharacterCount || 0,
        );
        const physicalSection = allSections[currentSectionIndex(allSections, context)] || section;
        return {
          chapterIndex: Number(section.dataset.mangatanChapterIndex || index),
          chapterProgress,
          characterCount: characterStart + Math.floor(characterLength * chapterProgress),
          spineIndex: Number(physicalSection.dataset.mangatanSpineIndex || 0),
        };
      };
      const metrics = () => {
        const root = scrollElement();
        const location = locationMetrics();
        if (pageMode) {
          return { offset: calculateProgress(), max: 1, ...location };
        }
        if (continuousVertical) {
          const context = continuousVerticalContext();
          return { offset: context.offset, max: context.max, ...location };
        }
        const max = Math.max(0, root.scrollHeight - window.innerHeight);
        return { offset: root.scrollTop || window.scrollY || 0, max, ...location };
      };
      const report = () => {
        progressFrame = 0;
        if (!ready || resizeTimer) return;
        // A resize reflows the columns before the event fires. Remember which
        // full-page image was visible while the layout was still stable.
        if (pageMode) {
          visibleMediaPage = document.elementFromPoint(
            window.innerWidth / 2, window.innerHeight / 2,
          )?.closest('.mangatan-full-page-media');
        }
        const current = metrics();
        settledFraction = current.max > 0 ? current.offset / current.max : 0;
        call('readerProgress', current);
      };
      const queueReport = () => { if (!progressFrame) progressFrame = requestAnimationFrame(report); };
      const fraction = () => calculateProgress();
      const setOffset = (value, behavior = 'auto') => {
        const root = scrollElement();
        if (pageMode) return setPageOffset(pageContext(), value);
        if (continuousVertical) {
          return setPageOffset(continuousVerticalContext(), value);
        }
        const max = Math.max(0, root.scrollHeight - window.innerHeight);
        const target = Math.max(0, Math.min(max, Number(value) || 0));
        root.scrollTo({ top: target, behavior });
        return target;
      };
      const restoreProgress = async (value) => {
        const progress = Math.max(0, Math.min(1, Number(value) || 0));
        await (document.fonts?.ready || Promise.resolve());
        if (continuousVertical) {
          const context = continuousVerticalContext();
          setPageOffset(context, progress * context.max);
          queueReport();
          return;
        }
        if (!pageMode) {
          const root = scrollElement();
          setOffset(progress * Math.max(0, root.scrollHeight - window.innerHeight));
          queueReport();
          return;
        }
        const context = pageContext();
        if (context.pageSize <= 0 || progress <= 0) {
          setPageOffset(context, 0);
          queueReport();
          return;
        }
        const target = setPageOffset(
          context,
          progress >= 1 ? context.max : alignToPage(context, progress * context.max),
        );
        // Finish the settling pass before applying a more precise bookmark
        // or passage. A deferred write would undo that position.
        await new Promise(resolve => requestAnimationFrame(resolve));
        const settled = pageContext();
        if (Math.abs(settled.offset - target) < 1) setPageOffset(settled, target);
        queueReport();
      };
      const jumpToFraction = (value) => restoreProgress(value);
      const jumpToAbsolute = (value) => {
        const context = readerLocationContext();
        const target = Math.max(0, Math.min(context.max, Number(value) || 0));
        if (pageMode && context.pageSize > 0) {
          setPageOffset(context, alignToPage(context, target));
        } else {
          setPageOffset(context, target);
        }
        queueReport();
      };
      const jumpToBookmark = (chapterIndex, progress, clearIsolation = true) => {
        if (clearIsolation) clearLogicalTarget();
        const context = readerLocationContext();
        const sections = epubSections;
        if (!sections.length) return false;
        const index = Math.max(
          0,
          Math.min(sections.length - 1, Number(chapterIndex) || 0),
        );
        if (!pageMode) {
          return jumpToChimahonProgress(sections[index], progress);
        }
        const { start, end } = chapterBounds(index, context);
        jumpToAbsolute(start + Math.max(0, Math.min(1, Number(progress) || 0)) * (end - start));
        return true;
      };
      const jumpToAdjacentChapter = (direction) => {
        const context = readerLocationContext();
        const sections = navigationSections;
        if (!sections.length) return false;
        const sign = Math.sign(Number(direction) || 0);
        if (!sign) return false;
        const target = sign > 0
          ? countBefore(sections, section => chapterStart(section, context) <= context.offset + 1)
          : countBefore(sections, section => chapterStart(section, context) < context.offset - 1) - 1;
        if (target < 0 || target >= sections.length) return false;
        const spineIndex = Number(
          sections[target].dataset.mangatanSpineIndex || 0,
        );
        jumpToLogicalSpine(spineIndex, false);
        return true;
      };
      const jumpToFragment = async (fragment) => {
        const id = String(fragment || '').replace(/^#/, '');
        const target = id && (document.getElementById(id) || document.getElementsByName(id)[0]);
        if (!target) return false;
        await (document.fonts?.ready || Promise.resolve());
        if (continuousVertical) {
          const context = continuousVerticalContext();
          const rect = target.getClientRects()[0] || target.getBoundingClientRect();
          setPageOffset(
            context,
            window.innerWidth - rect.right + context.offset,
          );
        } else if (!pageMode) {
          target.scrollIntoView({ block: 'start', behavior: 'auto' });
          keepHorizontalFlowCentred();
        } else {
          const context = pageContext();
          const rect = target.getClientRects()[0] || target.getBoundingClientRect();
          const absolute = context.axis === 'y'
            ? rect.top + context.offset
            : verticalWriting
              ? window.innerWidth - rect.right + context.offset
              : rect.left + context.offset;
          const offset = setPageOffset(context, alignToPage(context, absolute));
          requestAnimationFrame(() => setPageOffset(pageContext(), offset));
        }
        queueReport();
        return true;
      };
      const jumpToLogicalSpine = async (spineIndex, isolateChapter = true) => {
        const wanted = Number(spineIndex);
        const physical = content.querySelector(
          'section[data-mangatan-spine-index="' + wanted + '"]',
        );
        const target = logicalSections.find(
          (section) => Number(section.dataset.mangatanNavigationSpine) === wanted,
        ) || physical?.closest('.mangatan-logical-section');
        if (!target) return false;
        clearLogicalTarget();
        if (!pageMode && isolateChapter) {
          target.classList.add('mangatan-logical-target');
        }
        await (document.fonts?.ready || Promise.resolve());
        const first = target.querySelector('section[data-mangatan-spine-index]');
        const place = () => {
          const context = readerLocationContext();
          setPageOffset(context, chapterStart(first || target, context));
        };
        place();
        // Wait for both settling passes. Otherwise a subsequent preview
        // bookmark is overwritten by the pending jumps to the chapter top.
        for (let pass = 0; pass < 2; pass++) {
          await new Promise(resolve => requestAnimationFrame(resolve));
          place();
        }
        queueReport();
        return true;
      };
      const restorePreviewPosition = async (
        spineIndex,
        chapterIndex,
        chapterProgress,
      ) => {
        await jumpToLogicalSpine(spineIndex, true);
        return jumpToBookmark(chapterIndex, chapterProgress, false);
      };
      const scrollByPixels = (value) => {
        const before = readerLocationContext().offset;
        const after = setOffset(before + (Number(value) || 0), 'auto');
        queueReport();
        return Math.abs(after - before) > 1;
      };
      const scrollPage = (direction) => {
        clearLookup();
        if (!pageMode) {
          const before = readerLocationContext().offset;
          const viewport = continuousVertical
            ? window.innerWidth
            : window.innerHeight;
          setOffset(before + (Number(direction) || 0) * viewport * .88);
          const moved = Math.abs(readerLocationContext().offset - before) > 1;
          queueReport();
          return moved;
        }
        const context = pageContext();
        if (context.pageSize <= 0) return false;
        const sign = Math.sign(Number(direction) || 0);
        if (!sign) return false;
        if (sign > 0 && context.offset >= context.max - 1) return false;
        if (sign < 0 && context.offset <= 1) return false;
        const target = sign > 0
          ? Math.min(
              context.max,
              (Math.floor(context.offset / context.pageSize) + 1) * context.pageSize,
            )
          : Math.max(
              0,
              Math.floor(Math.max(0, context.offset - 1) / context.pageSize) * context.pageSize,
            );
        const actual = setPageOffset(context, target);
        requestAnimationFrame(() => setPageOffset(pageContext(), actual));
        const moved = Math.abs(actual - context.offset) > 1;
        queueReport();
        return moved;
      };
      const isIgnored = (node) => {
        const element = node?.nodeType === Node.TEXT_NODE ? node.parentElement : node;
        return !!element?.closest?.('rt, rp, rtc, script, style, textarea');
      };
      const walker = root => document.createTreeWalker(root, NodeFilter.SHOW_TEXT | NodeFilter.SHOW_ELEMENT, {
        acceptNode: node => {
          if (isIgnored(node)) return NodeFilter.FILTER_REJECT;
          if (node.nodeType === Node.TEXT_NODE || node.localName === 'br') return NodeFilter.FILTER_ACCEPT;
          return NodeFilter.FILTER_SKIP;
        },
      });
      const isLookupChar = (character) => /[\\p{Script=Hiragana}\\p{Script=Katakana}\\p{Script=Han}\\p{Script=Hangul}A-Za-z0-9々〆ヶー]/u.test(character || '');
      const sentenceBoundary = (character) => /[。！？!?\\n\\r]/u.test(character || '');
      const textContainer = (node) => node?.parentElement?.closest?.('p, li, blockquote, td, th, figcaption, div, section, h1, h2, h3, h4, h5, h6, .glossary-content') || content;
      const caretAt = (x, y) => {
        if (document.caretPositionFromPoint) {
          const position = document.caretPositionFromPoint(x, y);
          return position ? { node: position.offsetNode, offset: position.offset } : null;
        }
        const range = document.caretRangeFromPoint?.(x, y);
        return range ? { node: range.startContainer, offset: range.startOffset } : null;
      };
      const rangeContainsPoint = (range, x, y) => {
        const rects = Array.from(range.getClientRects());
        return rects.some((rect) => x >= rect.left && x <= rect.right && y >= rect.top && y <= rect.bottom);
      };
      const characterAt = (x, y) => {
        const hit = caretAt(x, y);
        if (!hit || hit.node?.nodeType !== Node.TEXT_NODE || isIgnored(hit.node)) return null;
        const value = hit.node.textContent || '';
        for (let offset of [hit.offset, hit.offset - 1, hit.offset + 1]) {
          if (offset > 0 && offset < value.length) {
            const code = value.charCodeAt(offset);
            if (code >= 0xdc00 && code <= 0xdfff) offset -= 1;
          }
          if (offset < 0 || offset >= value.length) continue;
          const character = String.fromCodePoint(value.codePointAt(offset));
          if (!isLookupChar(character)) continue;
          const range = document.createRange();
          range.setStart(hit.node, offset);
          range.setEnd(hit.node, offset + character.length);
          if (rangeContainsPoint(range, x, y)) return { node: hit.node, offset };
        }
        return null;
      };
      const sentenceFor = (startNode, startOffset) => {
        const before = []; const after = [];
        let node = startNode; let offset = startOffset;
        const tree = walker(textContainer(startNode)); tree.currentNode = node;
        while (node && node.nodeType === Node.TEXT_NODE) {
          const value = node.textContent || ''; let found = -1;
          for (let index = Math.min(offset - 1, value.length - 1); index >= 0; index--) {
            if (sentenceBoundary(value[index])) { found = index; break; }
          }
          before.push(value.slice(found + 1, offset));
          if (found >= 0) break;
          node = tree.previousNode(); offset = node ? (node.textContent || '').length : 0;
        }
        node = startNode; offset = startOffset; tree.currentNode = node;
        while (node && node.nodeType === Node.TEXT_NODE) {
          const value = node.textContent || ''; let end = value.length;
          for (let index = offset; index < value.length; index++) {
            if (sentenceBoundary(value[index])) { end = index + 1; break; }
          }
          after.push(value.slice(offset, end));
          if (end && sentenceBoundary(value[end - 1])) break;
          node = tree.nextNode(); offset = 0;
        }
        return (before.reverse().join('') + after.join('')).trim();
      };
      const scanLookup = (startNode, startOffset) => {
        const tree = walker(textContainer(startNode));
        tree.currentNode = startNode;
        let node = startNode;
        let offset = startOffset;
        let text = '';
        let length = 0;
        const ranges = [];
        while (node && node.nodeType === Node.TEXT_NODE && length < 32) {
          const value = node.textContent || '';
          const start = offset;
          while (offset < value.length && length < 32) {
            const character = String.fromCodePoint(value.codePointAt(offset));
            if (!isLookupChar(character)) {
              if (offset > start) ranges.push({ node, start, end: offset });
              return { text, ranges };
            }
            text += character;
            length += 1;
            offset += character.length;
          }
          if (offset > start) ranges.push({ node, start, end: offset });
          if (offset < value.length || length >= 32) break;
          node = tree.nextNode();
          offset = 0;
        }
        return { text, ranges };
      };
      const prefetchAt = (x, y) => {
        const hit = characterAt(x, y);
        if (!hit || (activeLookup?.originNode === hit.node &&
            activeLookup.originOffset === hit.offset)) return;
        const text = scanLookup(hit.node, hit.offset).text;
        if (!text || text === lastPrefetchedText) return;
        lastPrefetchedText = text;
        call('readerPrefetch', { text });
      };
      const highlightMatch = (count, expectedToken) => {
        if (!activeLookup || activeLookup.token !== Number(expectedToken)) return false;
        let remaining = Math.max(1, Number(count) || 1);
        const ranges = [];
        for (const source of activeLookup.ranges) {
          let offset = source.start;
          while (offset < source.end && remaining > 0) {
            const character = String.fromCodePoint(source.node.textContent.codePointAt(offset));
            const end = offset + character.length;
            const range = document.createRange();
            range.setStart(source.node, offset);
            range.setEnd(source.node, end);
            ranges.push(range);
            offset = end;
            // Dart's matched.length and DOM offsets both count UTF-16 units.
            remaining -= character.length;
          }
          if (remaining <= 0) break;
        }
        if (!ranges.length || typeof Highlight === 'undefined' || !CSS.highlights) return false;
        lookupHighlight = true;
        selected = null;
        action.style.display = 'none';
        window.getSelection()?.removeAllRanges();
        CSS.highlights.set('hoshi-selection', new Highlight(...ranges));
        return true;
      };
      const lookupAt = (x, y, existingHit = null) => {
        const hit = existingHit || characterAt(x, y);
        if (!hit) return null;
        const scan = scanLookup(hit.node, hit.offset);
        const query = scan.text;
        if (!query) return null;
        const lookupToken = ++nextLookupToken;
        activeLookup = {
          ranges: scan.ranges,
          token: lookupToken,
          originNode: hit.node,
          originOffset: hit.offset,
        };
        const range = document.createRange();
        const character = String.fromCodePoint(hit.node.textContent.codePointAt(hit.offset));
        range.setStart(hit.node, hit.offset);
        range.setEnd(hit.node, hit.offset + character.length);
        const rects = Array.from(range.getClientRects());
        const rect = rects.find((candidate) =>
          x >= candidate.left && x <= candidate.right &&
          y >= candidate.top && y <= candidate.bottom
        ) || range.getBoundingClientRect();
        return { text: query, sentence: sentenceFor(hit.node, hit.offset), left: rect.left, top: rect.top, right: rect.right, bottom: rect.bottom, lookupToken };
      };
      const hideAction = () => { action.style.display = 'none'; selected = null; };
      const selectionText = (selection) => {
        if (!selection?.rangeCount) return '';
        const fragment = selection.getRangeAt(0).cloneContents();
        fragment.querySelectorAll?.('rt, rp, script, style').forEach((element) => element.remove());
        return (fragment.textContent || '').trim();
      };
      const updateSelection = () => {
        if (lookupHighlight) { action.style.display = 'none'; selected = null; return; }
        const selection = window.getSelection(); const text = selectionText(selection);
        if (!text || !selection.rangeCount) { hideAction(); return; }
        const range = selection.getRangeAt(0);
        const rect = range.getBoundingClientRect();
        if (!rect || (!rect.width && !rect.height)) { hideAction(); return; }
        selected = {
          text,
          sentence: range.startContainer?.nodeType === Node.TEXT_NODE
            ? sentenceFor(range.startContainer, range.startOffset)
            : text,
          left: rect.left,
          top: rect.top,
          right: rect.right,
          bottom: rect.bottom,
        };
        const half = ${enableHighlights ? 106 : 60};
        action.style.left = Math.max(half, Math.min(window.innerWidth - half, rect.left + rect.width / 2)) + 'px';
        action.style.top = Math.max(42, rect.top - 8) + 'px'; action.style.display = 'block';
      };
      const clearLookup = (expectedToken) => {
        if (expectedToken != null && activeLookup?.token !== Number(expectedToken)) return false;
        lookupHighlight = false;
        activeLookup = null;
        // A dismissed hover popup must reopen when its word is hovered again.
        if (lookupOnHover) lastHeldLookupKey = null;
        window.getSelection()?.removeAllRanges();
        CSS.highlights?.get('hoshi-selection')?.clear();
        CSS.highlights?.delete('hoshi-selection');
        hideAction();
        return true;
      };
      const clearSelection = () => clearLookup();
      const triggerLookupAt = (x, y, hit = null, hover = false) => {
        if (!Number.isFinite(x) || !Number.isFinite(y)) return false;
        clearTimeout(prefetchTimer);
        hideAction();
        const lookup = lookupAt(x, y, hit);
        if (!lookup) { clearLookup(); return false; }
        lastPrefetchedText = '';
        if (hover) lookup.hover = true;
        call('readerDictionary', lookup);
        return true;
      };
      const pointsAtActiveLookup = (x, y) => {
        if (!activeLookup || !Number.isFinite(x) || !Number.isFinite(y)) {
          return false;
        }
        const hit = characterAt(x, y);
        return hit != null &&
          activeLookup.originNode === hit.node &&
          activeLookup.originOffset === hit.offset;
      };
      const dismissReaderDictionary = () => {
        call('readerDismissDictionary');
        clearLookup();
      };
      const hitKey = (hit) => {
        let nodeId = textNodeIds.get(hit.node);
        if (nodeId == null) {
          nodeId = ++nextTextNodeId;
          textNodeIds.set(hit.node, nodeId);
        }
        return nodeId + ':' + hit.offset;
      };
      // Hover lookups follow the pointer. Flutter owns the dismissal delay so
      // the pointer can cross the gap into the popup without closing it.
      const triggerHoverLookupAt = (x, y) => {
        const hit = Number.isFinite(x) && Number.isFinite(y)
          ? characterAt(x, y)
          : null;
        if (!hit) {
          if (!hoverMissReported) {
            hoverMissReported = true;
            call('readerHoverMiss');
          }
          return false;
        }
        const recovered = hoverMissReported;
        hoverMissReported = false;
        const key = hitKey(hit);
        if (key === lastHeldLookupKey) {
          if (recovered) call('readerHoverHit');
          return true;
        }
        lastHeldLookupKey = key;
        return triggerLookupAt(x, y, hit, true);
      };
      const handlePointerAt = (x, y, shiftKey = false) => {
        if (!Number.isFinite(x) || !Number.isFinite(y)) return;
        lastPointerX = x; lastPointerY = y;
        // The Flutter popup covers the page; the web view may still see the
        // pointer underneath it.
        if (popupHovered) return;
        clearTimeout(prefetchTimer);
        if (lookupOnHover) {
          triggerHoverLookupAt(x, y);
          return;
        }
        const shiftScan = lookupTrigger === 'shift' &&
          (shiftKey || shiftLookupActive);
        const middleScan = lookupTrigger === 'middleClick' && middleLookupActive;
        if (shiftScan || middleScan) {
          triggerHeldLookupAt(x, y);
        } else {
          prefetchTimer = setTimeout(() => prefetchAt(x, y), 70);
        }
      };
      // macOS WKWebView only delivers mouse moves after it becomes first
      // responder, so Flutter forwards its own hover positions here.
      const pointerAt = (x, y) => handlePointerAt(Number(x), Number(y));
      const pointerLeft = () => {
        if (!lookupOnHover || popupHovered) return;
        hoverMissReported = false;
        triggerHoverLookupAt(NaN, NaN);
      };
      const setPopupHovered = (hovered, recheck = true) => {
        popupHovered = Boolean(hovered);
        if (popupHovered || !lookupOnHover || !recheck) return;
        hoverMissReported = false;
        triggerHoverLookupAt(lastPointerX, lastPointerY);
      };
      const triggerHeldLookupAt = (x, y) => {
        if (!Number.isFinite(x) || !Number.isFinite(y)) {
          lastHeldLookupKey = null;
          clearLookup();
          call('readerDismissDictionary');
          return false;
        }
        const hit = characterAt(x, y);
        if (!hit) {
          lastHeldLookupKey = null;
          clearLookup();
          call('readerDismissDictionary');
          return false;
        }
        const key = hitKey(hit);
        if (key === lastHeldLookupKey) return true;
        lastHeldLookupKey = key;
        const triggered = triggerLookupAt(x, y, hit);
        if (!triggered) call('readerDismissDictionary');
        return triggered;
      };
      const setShiftLookupActive = (active) => {
        if (lookupTrigger !== 'shift' || lookupOnHover) return false;
        const wasActive = shiftLookupActive;
        shiftLookupActive = Boolean(active);
        if (!shiftLookupActive) { lastHeldLookupKey = null; return true; }
        if (wasActive) return true;
        lastHeldLookupKey = null;
        return triggerHeldLookupAt(lastPointerX, lastPointerY);
      };
      // Match NovelText's UTF-16 offsets even when inline tags divide a
      // paragraph. Build this index lazily for search, speech and reflow.
      let passages;
      const indexPassages = () => {
        const blocks = new Set(${jsonEncode(NovelText.blockTags.toList())});
        const ignored = new Set(${jsonEncode(NovelText.ignoredTags.toList())});
        passages = [];
        let nodes = [];
        const flush = () => {
          if (!nodes.length) return;
          const raw = nodes.map(n => n.data).join('');
          if (raw.trim()) passages.push({
            nodes, leading: raw.length - raw.trimStart().length, length: raw.trim().length,
          });
          nodes = [];
        };
        const visit = node => {
          if (node.nodeType === Node.TEXT_NODE) { nodes.push(node); return; }
          if (node.nodeType !== Node.ELEMENT_NODE || ignored.has(node.localName) ||
              node.hidden || node.getAttribute('aria-hidden') === 'true' ||
              node.style?.display === 'none' || node.style?.visibility === 'hidden') return;
          const block = blocks.has(node.localName);
          if (block) flush();
          node.childNodes.forEach(visit);
          if (block) flush();
        };
        visit(content);
        flush();
      };
      // Remember the first visible line, even in the middle of a long
      // paragraph. Ignore ruby readings just as search and speech do.
      const visiblePassage = () => {
        if (!passages) indexPassages();
        const range = new Range();
        for (let index = 0; index < passages.length; index++) {
          const line = passages[index];
          let offset = -line.leading;
          for (const node of line.nodes) {
            range.selectNodeContents(node);
            for (const rect of range.getClientRects()) {
              if (!rect.width || !rect.height || rect.right <= 0 || rect.bottom <= 0 ||
                  rect.left >= innerWidth || rect.top >= innerHeight) continue;
              const hit = caretAt(
                verticalWriting ? (rect.left + rect.right) / 2 : rect.left + 1,
                verticalWriting ? rect.top + 1 : (rect.top + rect.bottom) / 2,
              );
              const at = offset + (hit?.node === node ? hit.offset : 0);
              return [index, Math.max(0, Math.min(line.length - 1, at))];
            }
            offset += node.length;
          }
        }
        return null;
      };
      // Resolve text offsets using the same ruby-free runs as search and TTS.
      // Keep the exact occurrence even if the same word is repeated on a page.
      const selectionAnchor = (range, text) => {
        if (!passages) indexPassages();
        for (let i = 0; i < passages.length; i++) {
          const line = passages[i];
          let offset = -line.leading;
          for (const node of line.nodes) {
            if (range.intersectsNode(node)) {
              const local = node === range.startContainer ? range.startOffset : 0;
              const raw = line.nodes.map(n => n.data).join('');
              const tail = raw.slice(offset + local + line.leading);
              const start = offset + local + tail.length - tail.trimStart().length;
              if (start >= 0 && tail.trimStart().startsWith(text)) {
                return [i, start, start + text.length];
              }
              return null;
            }
            offset += node.length;
          }
        }
        return null;
      };
      const showPassage = (index, start, end, speech, restoring = false) => {
        const name = speech ? 'reader-speech' : 'reader-passage';
        window.CSS?.highlights?.delete(name);
        if (index < 0) return;
        if (!passages) indexPassages();
        const line = passages[index];
        if (!line) return;
        const ranges = [];
        let at = -line.leading;
        for (const node of line.nodes) {
          const from = Math.max(0, Math.max(0, start) - at);
          const to = Math.min(node.length, (end < 0 ? line.length : end) - at);
          if (from < to) {
            const range = new Range();
            range.setStart(node, from);
            range.setEnd(node, to);
            ranges.push(range);
          }
          at += node.length;
        }
        if (!ranges.length) return;
        if (!restoring && window.CSS?.highlights && window.Highlight) {
          CSS.highlights.set(name, new Highlight(...ranges));
        }
        const rect = ranges[0].getClientRects()[0];
        if (!rect) return;
        const context = readerLocationContext();
        const delta = context.axis === 'y' ? rect.top :
            (verticalWriting ? window.innerWidth - rect.right : rect.left);
        if (delta < 0 || delta >= context.pageSize || !speech) {
          const inset = pageMode ? 0 : (restoring ? 4 : context.pageSize * .3);
          jumpToAbsolute(context.offset + delta - inset);
        }
      };
      window.mangatanReader = {
        visiblePassage,
        showPassage,
        fraction,
        calculateProgress,
        restoreProgress,
        jumpToFraction,
        jumpToBookmark,
        restorePreviewPosition,
        jumpToAdjacentChapter,
        jumpToFragment,
        jumpToLogicalSpine,
        clearLogicalTarget,
        metrics,
        scrollByPixels,
        scrollPage,
        highlightMatch,
        clearLookup,
        clearSelection,
        setShiftLookupActive,
        pointerAt,
        pointerLeft,
        setPopupHovered,
        isReady: () => ready,
      };

      window.addEventListener('scroll', queueReport, { passive: true });
      scrollElement().addEventListener('scroll', queueReport, { passive: true });
      let resizedBeforeReady = false;
      window.addEventListener('resize', () => {
        measuredChapter = null;
        // Before the book is ready its position is still being restored:
        // the fraction read here would be the unrestored top, and restoring
        // it later would undo the restore. Opening places the book again
        // after a resize instead.
        if (!ready) {
          resizedBeforeReady = true;
          return;
        }
        // The resize event runs after reflow. Retain the last stable fraction
        // and remeasure every document, including text-only chapters.
        const savedFraction = settledFraction;
        clearTimeout(resizeTimer);
        resizeTimer = setTimeout(() => {
          resizeTimer = 0;
          measuredPageMax = measureLastContentPage();
          if (visibleMediaPage?.isConnected) {
            // After shrinking, the old scroll offset can exceed the new
            // last page. Use the actual offset to locate the image.
            jumpToAbsolute(sectionStart(visibleMediaPage, rawPageContext()));
          } else {
            restoreProgress(savedFraction);
          }
        }, 80);
      }, { passive: true });
      document.addEventListener('selectionchange', () => setTimeout(updateSelection, 0));
      document.addEventListener('mouseup', () => setTimeout(updateSelection, 0));
      document.addEventListener('touchend', () => setTimeout(updateSelection, 0), { passive: true });
      action.addEventListener('pointerdown', (event) => event.preventDefault());
      action.addEventListener('click', (event) => {
        event.preventDefault();
        event.stopPropagation();
        if (!selected) return;
        if (event.target.closest('[data-highlight]')) {
          const selection = window.getSelection();
          const anchor = selection?.rangeCount ? selectionAnchor(selection.getRangeAt(0), selected.text) : null;
          call('readerHighlight', {text: selected.text, anchor});
        } else {
          clearTimeout(prefetchTimer);
          lastPrefetchedText = '';
          call('readerDictionary', selected);
        }
        window.getSelection()?.removeAllRanges();
        hideAction();
      });
      document.addEventListener('pointermove', (event) => {
        if (event.pointerType && event.pointerType !== 'mouse') return;
        handlePointerAt(event.clientX, event.clientY, event.shiftKey);
      }, { passive: true });
      document.addEventListener('pointerdown', (event) => {
        tapOrigin = event.pointerType === 'touch' || event.pointerType === 'pen';
        if (event.button === 3) {
          event.preventDefault();
          event.stopPropagation();
          call('readerBack');
          return;
        }
        if (lookupTrigger === 'middleClick' && event.button === 1) {
          event.preventDefault();
          middleLookupActive = true;
          lastHeldLookupKey = null;
          if (event.target !== action && !selectionText(window.getSelection())) {
            triggerHeldLookupAt(event.clientX, event.clientY);
          }
        }
        if (!event.pointerType || event.pointerType === 'mouse') {
          lastPointerX = event.clientX; lastPointerY = event.clientY;
        }
        if (leftClickLookupEnabled(event) && event.button === 0 &&
            !action.contains(event.target)) {
          prefetchAt(event.clientX, event.clientY);
        }
      }, { passive: false });
      document.addEventListener('pointerup', (event) => {
        if (lookupTrigger !== 'middleClick' || !middleLookupActive) return;
        event.preventDefault();
        event.stopPropagation();
        middleLookupActive = false;
        lastHeldLookupKey = null;
      });
      document.addEventListener('pointercancel', () => {
        tapOrigin = false;
        middleLookupActive = false;
        lastHeldLookupKey = null;
      });
      document.addEventListener('auxclick', (event) => {
        if (event.button === 3) {
          event.preventDefault();
          event.stopPropagation();
          return;
        }
        if (lookupTrigger !== 'middleClick' || event.button !== 1) return;
        event.preventDefault();
        event.stopPropagation();
        middleLookupActive = false;
      }, true);
      const handleReaderClick = (event) => {
        if (action.contains(event.target)) return;
        const selection = window.getSelection(); if (selectionText(selection)) return;
        const link = event.target.closest?.('a[href]');
        if (link) { event.preventDefault(); clearLookup(); const href = link.getAttribute('href') || ''; if (href.startsWith('#')) jumpToFragment(href); else call('readerLink', href); return; }
        const image = event.target.closest?.('img[data-novel-image]');
        if (image) { clearLookup(); call('readerIllustration', image.dataset.novelImage || image.getAttribute('src')); return; }
        const hadActiveLookup = activeLookup != null;
        if (!tapOrigin && lookupOnHover && (!event.pointerType || event.pointerType === 'mouse')) {
          // Hovering already opened the word under the pointer; a click
          // closes it or falls through to the reader's tap zones.
          if (hadActiveLookup) {
            dismissReaderDictionary();
            return;
          }
        } else if (leftClickLookupEnabled(event)) {
          if (pointsAtActiveLookup(event.clientX, event.clientY)) {
            dismissReaderDictionary();
            return;
          }
          const triggered = lookupTrigger === 'shift' &&
              (event.shiftKey || shiftLookupActive)
            ? triggerHeldLookupAt(event.clientX, event.clientY)
            : triggerLookupAt(event.clientX, event.clientY);
          if (triggered) return;
        }
        if (hadActiveLookup) {
          dismissReaderDictionary();
          return;
        }
        clearLookup();
        call('readerTap', { x: event.clientX, y: event.clientY, width: window.innerWidth, height: window.innerHeight, tapZones });
      };
      // WebKit only synthesizes clicks for a tap on plain text when an
      // element in its ancestor chain handles clicks. Keep margin taps too.
      content.addEventListener('click', handleReaderClick);
      document.addEventListener('click', (event) => {
        if (!content.contains(event.target)) handleReaderClick(event);
        tapOrigin = false;
      });
      // A short one-finger swipe turns exactly one page. Leave continuous
      // scrolling and long-press selection to the platform.
      if (pageMode) {
        let swipe = null;
        content.addEventListener('touchstart', event => {
          const t = event.touches[0];
          swipe = event.touches.length === 1 && !selectionText(window.getSelection())
            ? {x:t.clientX,y:t.clientY,time:event.timeStamp} : null;
        }, {passive:true});
        content.addEventListener('touchmove', event => {
          if (!swipe || event.touches.length !== 1 || selectionText(window.getSelection())) {
            swipe = null;
            return;
          }
          const t = event.touches[0];
          if (Math.hypot(t.clientX-swipe.x,t.clientY-swipe.y)>8 && event.cancelable) event.preventDefault();
        }, {passive:false});
        content.addEventListener('touchcancel', () => { swipe = null; });
        content.addEventListener('touchend', event => {
          const start = swipe;
          swipe = null;
          if (!start || event.touches.length || selectionText(window.getSelection())) return;
          const t = event.changedTouches[0];
          const dx = t.clientX-start.x, dy = t.clientY-start.y;
          if (Math.max(Math.abs(dx),Math.abs(dy))<36 || event.timeStamp-start.time>750) return;
          if (event.cancelable) event.preventDefault();
          const direction = Math.sign(Math.abs(dx)>Math.abs(dy) ? (verticalWriting ? dx : -dx) : -dy);
          if (activeLookup) dismissReaderDictionary();
          if (!scrollPage(direction) && !epubSections.length) call('readerChapter', direction);
        }, {passive:false});
      }
      let pageSnapTimer = 0;
      document.addEventListener('wheel', (event) => {
        if (pageMode) {
          // Match the manga reader: every unmodified wheel signal is one
          // discrete page turn, even when several arrive before a frame.
          if (event.ctrlKey || event.metaKey) return;
          const pageDelta = event.deltaY !== 0 ? event.deltaY : event.deltaX;
          if (pageDelta === 0) return;
          event.preventDefault();
          scrollPage(pageDelta > 0 ? 1 : -1);
          return;
        }
        const rawDelta = Math.abs(event.deltaY) >= Math.abs(event.deltaX)
          ? event.deltaY
          : event.deltaX;
        const delta = rawDelta * (event.deltaMode === 1
          ? 18
          : event.deltaMode === 2
            ? (continuousVertical ? window.innerWidth : window.innerHeight)
            : 1);
        if (Math.abs(delta) < 1) return;
        // Explicitly bridge high-resolution trackpad wheels into the reader's
        // logical axis. WebView2 otherwise drops vertical two-finger deltas
        // when the EPUB itself scrolls horizontally.
        event.preventDefault();
        if (scrollByPixels(delta)) {
          return;
        }
        // A trackpad gesture must never turn into a chapter change merely
        // because the current layout has not finished measuring its extent.
      }, { passive: false });
      const touchCenter = (touches) => {
        if (!touches || touches.length < 2) return null;
        return {
          x: (touches[0].clientX + touches[1].clientX) / 2,
          y: (touches[0].clientY + touches[1].clientY) / 2,
        };
      };
      let twoFingerPan = null;
      document.addEventListener('touchstart', (event) => {
        const center = touchCenter(event.touches);
        if (!center) return;
        clearLookup();
        twoFingerPan = { ...center };
      }, { passive: true });
      document.addEventListener('touchmove', (event) => {
        if (!twoFingerPan) return;
        const center = touchCenter(event.touches);
        if (!center) return;
        const dx = twoFingerPan.x - center.x;
        const dy = twoFingerPan.y - center.y;
        const delta = Math.abs(dy) >= Math.abs(dx) ? dy : dx;
        twoFingerPan.x = center.x;
        twoFingerPan.y = center.y;
        if (Math.abs(delta) < .25) return;
        event.preventDefault();
        scrollByPixels(delta);
      }, { passive: false });
      const finishTwoFingerPan = (event) => {
        if (event.touches?.length >= 2) return;
        twoFingerPan = null;
      };
      document.addEventListener('touchend', finishTwoFingerPan, { passive: true });
      document.addEventListener('touchcancel', () => { twoFingerPan = null; }, { passive: true });
      content.addEventListener('scroll', () => {
        queueReport();
        if (!pageMode) return;
        clearTimeout(pageSnapTimer);
        pageSnapTimer = setTimeout(() => {
          const context = pageContext();
          if (context.pageSize <= 0) return;
          const target = context.offset >= context.max - 1
            ? context.max
            : Math.min(
                context.max,
                Math.round(context.offset / context.pageSize) * context.pageSize,
              );
          setPageOffset(context, target);
          queueReport();
        }, 120);
      }, { passive: true });
      document.addEventListener('keydown', (event) => {
        if (event.key === 'Escape' ||
            event.key === 'Backspace' ||
            event.key === 'BrowserBack') {
          event.preventDefault();
          event.stopPropagation();
          call('readerBack');
          return;
        }
        if (lookupTrigger === 'shift' && event.key === 'Shift' && !event.repeat) {
          event.preventDefault();
          event.stopPropagation();
          setShiftLookupActive(true);
          return;
        }
        if (event.key === 'PageDown') {
          event.preventDefault();
          if (!scrollPage(1)) call('readerChapter', 1);
        }
        if (event.key === 'PageUp') {
          event.preventDefault();
          if (!scrollPage(-1)) call('readerChapter', -1);
        }
        if ((pageMode || continuousVertical) &&
            (event.key === 'ArrowLeft' || event.key === 'ArrowRight')) {
          event.preventDefault();
          const forward = verticalWriting
            ? event.key === 'ArrowLeft'
            : event.key === 'ArrowRight';
          const direction = forward ? 1 : -1;
          if (!scrollPage(direction)) call('readerChapter', direction);
        }
        if (event.key.toLowerCase() === 'n') call('readerChapter', 1);
        if (event.key.toLowerCase() === 'm') call('readerChapter', -1);
      });
      document.addEventListener('keyup', (event) => {
        if (lookupTrigger !== 'shift' || event.key !== 'Shift') return;
        setShiftLookupActive(false);
      });
      window.addEventListener('blur', () => {
        shiftLookupActive = false;
        middleLookupActive = false;
        lastHeldLookupKey = null;
      });
      // The app turns pages for the arrow keys only while the page does not
      // have the keyboard, so tell it whenever that changes.
      const reportKeyboardFocus = () =>
        call('readerKeyboardFocus', document.hasFocus());
      window.addEventListener('focus', reportKeyboardFocus);
      window.addEventListener('blur', reportKeyboardFocus);
      reportKeyboardFocus();

      // Hoshi normalizes ruby base text before retaining DOM ranges. This
      // keeps lookup ranges stable while excluding furigana from scans.
      content.querySelectorAll('ruby').forEach((ruby) => {
        Array.from(ruby.childNodes).forEach((node) => {
          if (node.nodeType !== Node.TEXT_NODE) return;
          if ((node.textContent || '').trim()) {
            const span = document.createElement('span');
            span.textContent = node.textContent;
            node.replaceWith(span);
          } else {
            node.remove();
          }
        });
      });

      const classifyFullPageMedia = () => {
        if (!pageMode) return;
        for (const candidate of content.querySelectorAll(
          '[data-mangatan-full-page-candidate]',
        )) {
          const media = candidate.matches('img, svg')
            ? candidate
            : candidate.querySelector('img, svg');
          if (!media) continue;
          let width = 0;
          let height = 0;
          if (media.tagName.toLowerCase() === 'img') {
            width = media.naturalWidth;
            height = media.naturalHeight;
          } else {
            const viewBox = media.viewBox?.baseVal;
            width = viewBox?.width || media.width?.baseVal?.value || 0;
            height = viewBox?.height || media.height?.baseVal?.value || 0;
          }
          const rendered = media.getBoundingClientRect();
          width ||= rendered.width;
          height ||= rendered.height;
          if (width >= 300 || height >= 300) {
            candidate.classList.add('mangatan-full-page-media');
            // A bare cover is already the candidate. Its ancestors include
            // the entire chapter and must never become image wrappers.
            let wrapper = media === candidate ? null : media.parentElement;
            while (wrapper && wrapper !== candidate) {
              wrapper.classList.add('mangatan-full-page-media-wrapper');
              wrapper = wrapper.parentElement;
            }
          }
        }
      };

      if (pageMode && !verticalWriting) {
        const spacer = document.createElement('div');
        spacer.setAttribute('aria-hidden', 'true');
        spacer.style.display = 'block';
        spacer.style.breakInside = 'avoid';
        spacer.style.height = '100%';
        spacer.style.width = '${padding}vh';
        content.appendChild(spacer);
      }

      for (const image of document.images) image.addEventListener('error', () => image.classList.add('mangatan-hidden-style'), { once: true });
      const imagesReady = Promise.all(Array.from(document.images).map((image) => image.complete ? Promise.resolve() : new Promise((resolve) => { image.addEventListener('load', resolve, { once: true }); image.addEventListener('error', resolve, { once: true }); })));
      // A slow remote illustration must not block a readable chapter.
      ${book == null ? 'Promise.race([imagesReady, new Promise(resolve => setTimeout(resolve, 800))])' : 'imagesReady'}
        .then(() => classifyFullPageMedia())
        .then(() => new Promise((resolve) => setTimeout(resolve, 50)))
        .then(() => document.fonts?.ready)
        .then(async () => {
          fitOrthogonalBlocks();
          // The web view can still be taking its final size while the book
          // opens. A resize reflows the text under the position just
          // restored, so place the book again until a pass completes
          // without one.
          for (let attempt = 0; attempt < 4; attempt += 1) {
            resizedBeforeReady = false;
            measuredPageMax = measureLastContentPage();
            await restoreProgress(initialProgress);
            if (initialPassage) {
              const [paragraph, offset] = initialPassage;
              showPassage(paragraph, offset, offset + 1, false, true);
            } else if (initialSpineIndex !== null) {
              await jumpToLogicalSpine(initialSpineIndex);
            } else if (
              initialChapterIndex !== null &&
              initialChapterProgress !== null
            ) {
              await jumpToBookmark(
                initialChapterIndex,
                initialChapterProgress,
              );
            }
            await new Promise((resolve) => requestAnimationFrame(
              () => requestAnimationFrame(resolve),
            ));
            if (!resizedBeforeReady) break;
          }
        })
        .catch((error) => {
          console.error('Mangatan EPUB initialization failed', error);
        })
        .then(() => {
          ready = true;
          queueReport();
          call('readerReady', { textLength: (content.innerText || '').trim().length, metrics: metrics() });
        });
    })();
  </script>
</body>
</html>''';
}

// Mixed orientation needs vertical alternates in the chosen font. Without
// them some WebViews leave quotes and long vowel marks horizontal. Ask
// the engine to turn just those runs from horizontal glyphs, including
// when the font also has vertical forms. Keep the original text for native
// selection, dictionary searches, speech and UTF-16 bookmark offsets.
final _verticalPunctuation = RegExp(r'[「」『』〈〉《》【】〔〕〖〗〘〙〚〛（）［］｛｝―—…‥ー]+');

void _orientVerticalPunctuation(dom.Element? parent) {
  if (parent == null) return;
  final children = parent.nodes;
  for (var i = children.length - 1; i >= 0; i--) {
    final node = children[i];
    if (node is dom.Element) {
      if (!const {
        'svg',
        'math',
        'textarea',
        'template',
      }.contains(node.localName)) {
        _orientVerticalPunctuation(node);
      }
      continue;
    }
    if (node is! dom.Text) continue;
    final text = node.data;
    var offset = 0;
    final parts = <dom.Node>[];
    for (final match in _verticalPunctuation.allMatches(text)) {
      if (match.start > offset) {
        parts.add(dom.Text(text.substring(offset, match.start)));
      }
      parts.add(
        dom.Element.tag('span')
          ..classes.add('mangatan-vertical-punctuation')
          ..text = match.group(0)!,
      );
      offset = match.end;
    }
    if (parts.isEmpty) continue;
    if (offset < text.length) parts.add(dom.Text(text.substring(offset)));
    node.remove();
    children.insertAll(i, parts);
  }
}

/// Marks structurally standalone media for size classification in the reader.
///
/// EPUBs commonly wrap full-page illustrations in several empty `div`, `p`,
/// or `span` elements. Promote the outermost media-only wrapper so its margins
/// cannot leave text in the same column. Text-bearing wrappers, headings,
/// gaiji, and explicitly small media stay in the normal text flow.
void _markFullPageMediaCandidates(dom.Document document) {
  final body = document.body;
  if (body == null) return;

  final media = <dom.Element>[
    ...body.querySelectorAll('img'),
    ...body
        .querySelectorAll('svg')
        .where((element) => element.querySelector('image') != null),
  ];
  for (final element in media) {
    if (_hasInlineMediaSignal(element) || _hasSmallAuthoredDimension(element)) {
      continue;
    }

    dom.Element candidate = element;
    dom.Element? parent = element.parent;
    var hasInlineContext = false;
    while (parent != null && parent != body && !_isReaderSection(parent)) {
      if (_isHeading(parent) || _hasInlineMediaSignal(parent)) {
        hasInlineContext = true;
        break;
      }
      if (_containsOnlyMediaBranch(parent, candidate)) {
        candidate = parent;
        parent = parent.parent;
        continue;
      }
      if (_hasMeaningfulTextOutside(parent, candidate) ||
          _hasOtherMediaOutside(parent, candidate)) {
        hasInlineContext = true;
      }
      break;
    }
    if (parent != null &&
        _inlineMediaContextElements.contains(candidate.localName) &&
        _hasInlineSiblingContent(parent, candidate)) {
      hasInlineContext = true;
    }
    if (!hasInlineContext) {
      candidate.attributes['data-mangatan-full-page-candidate'] = 'true';
      // Some EPUBs wrap a cover in a page-sized SVG that stretches its
      // viewBox. CSS object-fit cannot control the SVG's internal scaling.
      if (element.localName == 'svg' &&
          element.attributes['preserveAspectRatio']?.trim() == 'none') {
        element.attributes['preserveAspectRatio'] = 'xMidYMid meet';
      }
    }
  }
}

bool _isReaderSection(dom.Element element) =>
    (element.localName == 'section' &&
        element.attributes.containsKey('data-mangatan-spine-index')) ||
    element.classes.contains('mangatan-logical-section');

bool _isHeading(dom.Element element) =>
    const {'h1', 'h2', 'h3', 'h4', 'h5', 'h6'}.contains(element.localName);

bool _hasInlineMediaSignal(dom.Element element) {
  final classNames = element.classes
      .map((name) => name.toLowerCase())
      .where((name) => !_cssDisplayUtilityClass.hasMatch(name))
      .join(' ');
  if (RegExp(
    r'(^|[\s_-])(gaiji(?:-line)?|inline(?:-img|-image)?|emoji|illus(?:tration)?|float[-_]?img|decorat(?:ive|ion)?)([\s_-]|$)',
  ).hasMatch(classNames)) {
    return true;
  }
  return element.attributes.entries.any((attribute) {
    final name = attribute.key.toString().toLowerCase();
    return name.endsWith('type') &&
        attribute.value.toLowerCase().contains('illustration');
  });
}

/// Class names that only say how the element is displayed, such as the
/// `display-inline-block` that EBPAJ and Kobo books put around full-page
/// artwork. Their "inline" is CSS layout, not a sign of an inline image.
final _cssDisplayUtilityClass = RegExp(
  r'^(?:display[-_])?inline[-_](?:block|flex|grid|table)$|^display[-_]inline$',
);

bool _hasSmallAuthoredDimension(dom.Element element) =>
    const ['width', 'height'].any((name) {
      final value = element.attributes[name];
      if (value == null) return false;
      final match = RegExp(r'^\s*(\d+(?:\.\d+)?)\s*(?:px)?\s*$')
          .firstMatch(value);
      final dimension = double.tryParse(match?.group(1) ?? '');
      return dimension != null && dimension < 300;
    });

bool _containsOnlyMediaBranch(dom.Element container, dom.Element branch) {
  if (_hasMeaningfulTextOutside(container, branch)) return false;
  final otherMedia = <dom.Element>[
    ...container.querySelectorAll('img'),
    ...container
        .querySelectorAll('svg')
        .where((element) => element.querySelector('image') != null),
  ];
  return otherMedia.every(
    (element) => identical(element, branch) || _isInside(element, branch),
  );
}

bool _hasOtherMediaOutside(dom.Element container, dom.Element branch) {
  final media = <dom.Element>[
    ...container.querySelectorAll('img'),
    ...container
        .querySelectorAll('svg')
        .where((element) => element.querySelector('image') != null),
  ];
  return media.any(
    (element) => !identical(element, branch) && !_isInside(element, branch),
  );
}

/// Whether [node] sits anywhere under [ancestor]. The html package's
/// `contains` only looks at direct children, so a picture nested a level
/// deeper read as other media beside its own branch.
bool _isInside(dom.Node node, dom.Node ancestor) {
  for (var parent = node.parent; parent != null; parent = parent.parent) {
    if (identical(parent, ancestor)) return true;
  }
  return false;
}

const _inlineMediaContextElements = {
  'a',
  'b',
  'bdi',
  'bdo',
  'cite',
  'code',
  'data',
  'em',
  'i',
  'img',
  'label',
  'mark',
  'q',
  'ruby',
  's',
  'small',
  'span',
  'strong',
  'sub',
  'sup',
  'svg',
  'time',
  'u',
  'var',
};

bool _hasInlineSiblingContent(dom.Element container, dom.Element branch) {
  return container.nodes.any((node) {
    if (identical(node, branch)) return false;
    if (node is dom.Text) return node.data.trim().isNotEmpty;
    return node is dom.Element &&
        _inlineMediaContextElements.contains(node.localName) &&
        node.text.trim().isNotEmpty;
  });
}

bool _hasMeaningfulTextOutside(dom.Node node, dom.Element excludedBranch) {
  if (identical(node, excludedBranch)) return false;
  if (node is dom.Text) return node.data.trim().isNotEmpty;
  return node.nodes.any(
    (child) => _hasMeaningfulTextOutside(child, excludedBranch),
  );
}

void _sanitizeEpubDocument(dom.Document document) {
  document
      .querySelectorAll(
        'script, style, iframe, object, embed, base, meta[http-equiv]',
      )
      .forEach((element) => element.remove());
  for (final element in document.querySelectorAll('*')) {
    // Foreign-content attributes such as SVG's `xlink:href` are keyed by
    // [dom.AttributeName], so look them up by the original key.
    for (final key in element.attributes.keys.toList()) {
      final lower = (key is dom.AttributeName ? key.name : key.toString())
          .toLowerCase();
      final value = element.attributes[key] ?? '';
      if (lower.startsWith('on') || lower == 'srcdoc' || _isScriptUrl(value)) {
        element.attributes.remove(key);
        continue;
      }
      if (lower == 'style') {
        final sanitized = _sanitizeEpubStylesheet(value);
        if (sanitized.trim().isEmpty) {
          element.attributes.remove(key);
        } else {
          element.attributes[key] = sanitized;
        }
      }
    }
  }
}

/// Matches URLs that run script when followed. The reader's click handler
/// does not catch every navigation (an active selection, SVG `xlink:href`,
/// form actions), so these never reach the page. Browsers ignore ASCII
/// whitespace and control characters inside a scheme, hence the stripping.
bool _isScriptUrl(String value) {
  final scheme = value.replaceAll(RegExp(r'[\x00-\x20]'), '').toLowerCase();
  return scheme.startsWith('javascript:') ||
      scheme.startsWith('vbscript:') ||
      scheme.startsWith('data:text/html');
}

/// Publisher CSS is valuable for typography and images, but real EPUBs also
/// routinely ship rules intended for a specific reader shell (including
/// `display:none` on the entire document). Keep local layout/font rules while
/// removing declarations that can turn a valid chapter into a blank reader.
List<int> _resourceBytesForReader(EpubResource resource) {
  if (!resource.name.toLowerCase().endsWith('.css')) return resource.content;
  final stylesheet = utf8.decode(resource.content, allowMalformed: true);
  return utf8.encode(_sanitizeEpubStylesheet(stylesheet));
}

String _sanitizeEpubStylesheet(String stylesheet) => stylesheet
    .replaceAll(
      RegExp(
        r'''@import\s+(?:url\(\s*)?['"]?(?:https?:|//|javascript:)[^;]*;?''',
        caseSensitive: false,
      ),
      '',
    )
    .replaceAll(
      RegExp(r'''url\(\s*['"]?\s*javascript:[^)]*\)''', caseSensitive: false),
      'url()',
    )
    .replaceAll(RegExp(r'expression\s*\([^)]*\)', caseSensitive: false), '')
    .replaceAll(
      RegExp(
        r'(?:display\s*:\s*none|visibility\s*:\s*hidden|content-visibility\s*:\s*hidden|opacity\s*:\s*0(?:\.0*)?)(?:\s*!important)?\s*;?',
        caseSensitive: false,
      ),
      '',
    );

void _rewriteEpubResourceUrls(
  dom.Document document,
  List<EpubResource> images, {
  required String? chapterHref,
  required String? Function(EpubResource resource)? resourceUrlFor,
}) {
  final elements = document.querySelectorAll('img, image');
  if (elements.isEmpty) return;
  // Prefer exact paths when several chapters contain a cover.png. Retain
  // the first basename match as a fallback for incomplete publisher paths.
  final byPath = <String, EpubResource>{};
  final byName = <String, EpubResource>{};
  for (final image in images) {
    final path = _normalizeEpubPath(image.name);
    byPath[path] ??= image;
    byName[p.posix.basename(path).toLowerCase()] ??= image;
  }
  for (final element in elements) {
    // Pagination waits for local artwork to settle before jumping to the
    // saved position. A lazy image on a later page may never start loading.
    element.attributes.remove('loading');
    if (images.isEmpty) continue;
    final attribute = _imageSourceAttribute(element);
    if (attribute == null) continue;
    final source = element.attributes[attribute];
    if (source == null || _isExternalResource(source)) continue;
    final path = _resolveEpubPath(source, chapterHref);
    final resource =
        byPath[path] ?? byName[p.posix.basename(path).toLowerCase()];
    if (resource == null) continue;
    final url = resourceUrlFor?.call(resource);
    element.attributes[attribute] =
        url ??
        'data:${_mimeType(resource.name)};base64,${base64Encode(resource.content)}';
  }
}

Object? _imageSourceAttribute(dom.Element element) {
  if (element.attributes.containsKey('src')) return 'src';
  if (element.attributes.containsKey('href')) return 'href';
  for (final attribute in element.attributes.keys) {
    if (attribute is dom.AttributeName &&
        attribute.prefix == 'xlink' &&
        attribute.name == 'href') {
      return attribute;
    }
  }
  return null;
}

String _preservedStylesheetLinks(
  dom.Document document,
  List<EpubResource> stylesheets,
  String? chapterHref,
  String? Function(EpubResource resource)? resourceUrlFor,
) {
  final links = <String>[];
  for (final link in document.querySelectorAll('link[rel]')) {
    final rel = link.attributes['rel']?.toLowerCase() ?? '';
    final href = link.attributes['href'];
    if (!rel.contains('stylesheet') ||
        href == null ||
        _isExternalResource(href)) {
      continue;
    }
    final normalized = _resolveEpubPath(href, chapterHref);
    final stylesheet = stylesheets
        .where((resource) => _normalizeEpubPath(resource.name) == normalized)
        .firstOrNull;
    if (stylesheet != null) {
      final localHref = resourceUrlFor?.call(stylesheet) ?? href;
      links.add(
        '<link rel="stylesheet" href="${_escapeHtmlAttribute(localHref)}">',
      );
    }
  }
  return links.join('\n  ');
}

String _resolveEpubPath(String source, String? chapterHref) {
  final clean = _normalizeEpubPath(source);
  final chapter = _safeArchivePath(chapterHref ?? '');
  if (chapter == null || clean.startsWith('/')) {
    return clean.replaceFirst(RegExp(r'^/+'), '');
  }
  return p.posix.normalize(p.posix.join(p.posix.dirname(chapter), clean));
}

String _normalizeEpubPath(String value) {
  final beforeFragment = value
      .split('#')
      .first
      .split('?')
      .first
      .replaceAll('\\', '/');
  // EPUB paths often mix literal Japanese characters with URL escapes.
  // Uri.decodeComponent rejects a whole string containing non-ASCII text.
  final decoded = beforeFragment.replaceAllMapped(_encodedEpubBytes, (match) {
    final bytes = match[0]!;
    try {
      return Uri.decodeComponent(bytes);
    } on FormatException {
      return bytes;
    }
  });
  return p.posix
      .normalize(decoded.replaceAll('\\', '/'))
      .replaceFirst(RegExp(r'^\./'), '');
}

final _encodedEpubBytes = RegExp(r'(?:%[0-9A-Fa-f]{2})+');

String? _safeArchivePath(String value) {
  final normalized = _normalizeEpubPath(value).replaceFirst(RegExp(r'^/+'), '');
  if (normalized.isEmpty ||
      normalized == '.' ||
      normalized == '..' ||
      normalized.contains('\x00') ||
      RegExp(r'(^|/)[a-zA-Z]:').hasMatch(normalized) ||
      normalized.startsWith('../') ||
      normalized.contains('/../')) {
    return null;
  }
  return normalized;
}

String _relativeUrl(String target, String? from) {
  final base = p.posix.dirname(_safeArchivePath(from ?? '') ?? 'reader.xhtml');
  final relative = p.posix.relative(target, from: base);
  return relative.split('/').map(Uri.encodeComponent).join('/');
}

String _resourceKey(EpubResource resource) =>
    _normalizeEpubPath(resource.name).toLowerCase();

String _documentHrefFromDocument(String document) {
  final match = RegExp(r'data-mangatan-reader-href="([^"]+)"')
      .firstMatch(document);
  return match?.group(1) ?? '';
}

bool _isExternalResource(String source) {
  final trimmed = source.trim().toLowerCase();
  return trimmed.startsWith('data:') ||
      trimmed.startsWith('http://') ||
      trimmed.startsWith('https://') ||
      trimmed.startsWith('javascript:') ||
      trimmed.startsWith('file:');
}

bool _sameLocalFile(Uri first, Uri second) {
  try {
    final firstPath = first.toFilePath(windows: Platform.isWindows);
    final secondPath = second.toFilePath(windows: Platform.isWindows);
    return p.equals(p.normalize(firstPath), p.normalize(secondPath));
  } catch (_) {
    return first.replace(query: '', fragment: '') ==
        second.replace(query: '', fragment: '');
  }
}

bool _sameReaderDocument(Uri first, Uri second) {
  if (first.scheme == 'file' && second.scheme == 'file') {
    return _sameLocalFile(first, second);
  }
  return first.scheme == second.scheme &&
      first.host == second.host &&
      first.port == second.port &&
      first.path == second.path;
}

String _escapeHtmlAttribute(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('"', '&quot;')
    .replaceAll('<', '&lt;');

double _javascriptNumber(Object? value, {double fallback = 0}) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? fallback;
}

bool _javascriptBool(Object? value) =>
    value == true || value?.toString().toLowerCase() == 'true';

bool? _javascriptNullableBool(Object? value) {
  if (value == true || value?.toString().toLowerCase() == 'true') return true;
  if (value == false || value?.toString().toLowerCase() == 'false') {
    return false;
  }
  return null;
}

Color _color(String value, Color fallback) {
  final normalized = value.trim().replaceFirst('#', '');
  final parsed = int.tryParse(
    normalized.length == 6 ? 'FF$normalized' : normalized,
    radix: 16,
  );
  return parsed == null ? fallback : Color(parsed);
}

String _safeCssColor(String value, String fallback) =>
    RegExp(r'^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$').hasMatch(value.trim())
    ? value.trim()
    : fallback;

String _mimeType(String name) {
  final lower = name.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.gif')) return 'image/gif';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.avif')) return 'image/avif';
  if (lower.endsWith('.heic')) return 'image/heic';
  if (lower.endsWith('.heif')) return 'image/heif';
  if (lower.endsWith('.jxl')) return 'image/jxl';
  if (lower.endsWith('.svg')) return 'image/svg+xml';
  return 'image/jpeg';
}
