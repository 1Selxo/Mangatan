import 'package:mangayomi/modules/reader_common/volume_page_turns.dart';

import 'utils/reading_time.dart';

import 'package:mangayomi/services/reading_profiles.dart';

import 'utils/novel_notebook.dart';
import 'widgets/novel_book_tools.dart';

import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:mangayomi/modules/reader_common/missing_chapters_warning.dart';
import 'package:mangayomi/services/external_browser.dart';
import 'package:mangayomi/modules/reader_common/key_bindings.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_qjs/quickjs/ffi.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/main.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/epub_book_progress.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/repositories/chapter_repository.dart';
import 'package:mangayomi/modules/reader_common/mixins/reader_gestures.dart';
import 'package:mangayomi/modules/reader_common/widgets/auto_scroll_button.dart';
import 'package:mangayomi/modules/reader_common/widgets/reader_app_bar.dart';
import 'package:mangayomi/modules/mining/reader_lookup_trigger.dart';
import 'package:mangayomi/modules/mining/widgets/reader_ocr_overlay.dart';
import 'package:mangayomi/modules/mining/widgets/dictionary_lookup_popup.dart';
import 'package:mangayomi/providers/reader_state_provider.dart';
import 'package:mangayomi/modules/novel/novel_reader_controller_provider.dart';
import 'package:mangayomi/modules/more/statistics/widgets/novel_stats_sheet.dart';
import 'package:mangayomi/modules/novel/novel_reader_progress.dart';
import 'package:mangayomi/services/statistics/immersion_stats_storage.dart';
import 'package:mangayomi/services/statistics/novel_statistics_tracker.dart';
import 'package:mangayomi/services/sync/chimahon_novel_progress_adapter.dart';
import 'package:mangayomi/modules/novel/tts/novel_tts_service.dart';
import 'package:mangayomi/modules/novel/tts/tts_player_bar.dart';
import 'package:mangayomi/modules/novel/tts/tts_settings_tab.dart';
import 'package:mangayomi/modules/novel/widgets/novel_reader_settings_sheet.dart';
import 'package:mangayomi/modules/novel/widgets/novel_dictionary_selection.dart';
import 'package:mangayomi/modules/novel/widgets/ttsu_epub_reader.dart';
import 'package:mangayomi/modules/novel/utils/novel_custom_fonts.dart';
import 'package:mangayomi/modules/more/settings/appearance/providers/app_font_family.dart';
import 'package:mangayomi/modules/novel/utils/novel_reader_fonts.dart';
import 'package:mangayomi/modules/widgets/custom_draggable_tabbar.dart';
import 'package:mangayomi/modules/widgets/desktop_back_navigation_handler.dart';
import 'package:mangayomi/modules/widgets/extension_error_state.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/services/epub_chapter_metadata.dart';
import 'package:mangayomi/services/get_html_content.dart';
import 'package:mangayomi/services/webview_url.dart';
import 'package:mangayomi/src/rust/api/epub.dart';
import 'package:mangayomi/utils/headers.dart';
import 'package:mangayomi/modules/novel/utils/novel_text.dart';
import 'package:mangayomi/modules/novel/widgets/novel_chapter_search.dart';
import 'package:mangayomi/modules/novel/widgets/novel_illustrations.dart';
import 'package:mangayomi/modules/novel/widgets/novel_ruby.dart';
import 'package:shiori/shiori.dart' show ShioriMenuItem;
import 'package:mangayomi/utils/platform_utils.dart';
import 'package:mangayomi/utils/system_ui.dart';
import 'package:mangayomi/utils/utils.dart';
import 'package:mangayomi/router/push_router.dart';
import 'package:mangayomi/utils/extensions/build_context_extensions.dart';
import 'package:window_manager/window_manager.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:html/dom.dart' as dom;

typedef DoubleClickAnimationListener = void Function();

enum NovelReaderTapAction { previousPage, toggleUi, nextPage }

enum EpubReturnButtonEdge { top, bottom, left, right }

EpubReturnButtonEdge epubReturnButtonEdgeFor({
  required EpubReadingLayout layout,
  required bool targetAfterSavedPosition,
}) {
  return switch (layout) {
    EpubReadingLayout.horizontalContinuous =>
      targetAfterSavedPosition
          ? EpubReturnButtonEdge.top
          : EpubReturnButtonEdge.bottom,
    EpubReadingLayout.horizontalPaged =>
      targetAfterSavedPosition
          ? EpubReturnButtonEdge.left
          : EpubReturnButtonEdge.right,
    EpubReadingLayout.verticalPaged || EpubReadingLayout.verticalContinuous =>
      targetAfterSavedPosition
          ? EpubReturnButtonEdge.right
          : EpubReturnButtonEdge.left,
  };
}

Color _parseNovelReaderColor(String value, {Color? fallback}) {
  try {
    final hex = value.trim().replaceAll('#', '');
    if (hex.length == 6) {
      return Color(int.parse('FF$hex', radix: 16));
    }
    if (hex.length == 8) {
      return Color(int.parse(hex, radix: 16));
    }
  } catch (_) {
    // Fall through to the configured fallback.
  }
  return fallback ?? Colors.grey;
}

class NovelReaderRouteArgs {
  const NovelReaderRouteArgs({
    required this.chapterId,
    this.initialProgress,
    this.passage,
    this.initialEpubSpineIndex,
  });

  final int chapterId;
  final double? initialProgress;
  final BookHit? passage;
  final int? initialEpubSpineIndex;
}

String normalizeEpubReaderReference(String? value) {
  if (value == null || value.isEmpty) return '';
  final withoutSuffix = value.split('#').first.split('?').first;
  String decoded;
  try {
    decoded = Uri.decodeComponent(withoutSuffix);
  } catch (_) {
    decoded = withoutSuffix;
  }
  final parts = <String>[];
  for (final part in decoded.replaceAll('\\', '/').split('/')) {
    if (part.isEmpty || part == '.') continue;
    if (part == '..') {
      if (parts.isNotEmpty) parts.removeLast();
    } else {
      parts.add(part);
    }
  }
  return parts.join('/');
}

NovelReaderTapAction novelReaderTapActionForPosition({
  required Offset position,
  required Size viewport,
  required bool usePageTapZones,
  bool reverseHorizontal = false,
}) {
  if (!usePageTapZones || viewport.width <= 0 || viewport.height <= 0) {
    return NovelReaderTapAction.toggleUi;
  }

  final verticalRatio = position.dy / viewport.height;
  if (verticalRatio < 2 / 9) return NovelReaderTapAction.previousPage;
  if (verticalRatio > 7 / 9) return NovelReaderTapAction.nextPage;

  final horizontalRatio = position.dx / viewport.width;
  if (horizontalRatio < 1 / 3) {
    return reverseHorizontal
        ? NovelReaderTapAction.nextPage
        : NovelReaderTapAction.previousPage;
  }
  if (horizontalRatio > 2 / 3) {
    return reverseHorizontal
        ? NovelReaderTapAction.previousPage
        : NovelReaderTapAction.nextPage;
  }
  return NovelReaderTapAction.toggleUi;
}

class NovelReaderView extends ConsumerWidget {
  final int chapterId;
  final double? initialProgress;
  final BookHit? passage;
  final int? initialEpubSpineIndex;
  NovelReaderView({
    super.key,
    required this.chapterId,
    this.initialProgress,
    this.passage,
    this.initialEpubSpineIndex,
  });
  late final Chapter _requestedChapter = isar.chapters.getSync(chapterId)!;

  EpubBookProgress? _epubBookmark() {
    final mangaId = _requestedChapter.mangaId;
    final archivePath = _requestedChapter.archivePath;
    if (!isEpubNavigationChapter(_requestedChapter) ||
        mangaId == null ||
        archivePath == null ||
        archivePath.isEmpty) {
      return null;
    }
    return isar.epubBookProgress
        .filter()
        .mangaIdEqualTo(mangaId)
        .archivePathEqualTo(archivePath)
        .findFirstSync();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookmark = _epubBookmark();
    final result = ref.watch(
      getHtmlContentProvider(chapter: _requestedChapter),
    );

    return NovelWebView(
      chapter: _requestedChapter,
      result: result,
      initialProgress: initialProgress,
      passage: passage,
      initialEpubChapterIndex: bookmark?.chapterIndex,
      initialEpubChapterProgress: bookmark?.progress,
      initialEpubCharacterCount: bookmark?.characterCount,
      initialEpubHasSavedPosition:
          bookmark != null &&
          (bookmark.lastModified != null ||
              bookmark.chapterIndex > 0 ||
              bookmark.progress > 0 ||
              bookmark.characterCount > 0),
      initialEpubSpineIndex: initialEpubSpineIndex,
    );
  }
}

class NovelWebView extends ConsumerStatefulWidget {
  const NovelWebView({
    super.key,
    required this.chapter,
    required this.result,
    this.initialProgress,
    this.passage,
    this.initialEpubChapterIndex,
    this.initialEpubChapterProgress,
    this.initialEpubCharacterCount,
    this.initialEpubHasSavedPosition = false,
    this.initialEpubSpineIndex,
  });

  final Chapter chapter;
  final AsyncValue<(String, EpubNovel?)> result;
  final double? initialProgress;
  final BookHit? passage;
  final int? initialEpubChapterIndex;
  final double? initialEpubChapterProgress;
  final int? initialEpubCharacterCount;
  final bool initialEpubHasSavedPosition;
  final int? initialEpubSpineIndex;

  @override
  ConsumerState createState() {
    return _NovelWebViewState();
  }
}

class _NovelWebViewState extends ConsumerState<NovelWebView>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  /// Resolved in [initState], not lazily.
  ///
  /// As a `late` field with an initialiser this was read for the first time
  /// by whatever touched it first, and on a reader closed before its first
  /// build got that far, that was `dispose()`. Riverpod forbids `ref` there:
  /// it needs the BuildContext, and the element is already deactivated. See
  /// issue #949, reported from the novel reader on 0.8.9.
  late final NovelReaderController _readerController;
  final _scrollController = ScrollController(
    initialScrollOffset: 0,
    keepScrollOffset: true,
  );
  final _readerSurface = HoshiNovelReaderController();
  late final _readingLayout = ValueNotifier(
    EpubReadingLayout.values[ref.read(novelEpubReadingLayoutStateProvider)],
  );
  Timer? _progressPersistDebounce;
  bool _isDisposed = false;
  bool _chapterTransitionInProgress = false;
  bool _backNavigationInProgress = false;
  bool _dictionaryPopupPrewarmed = false;
  // Renderer availability is independent of where the chapter came from.
  String? _browserError;
  bool get _usingBrowserReader => _browserError == null;
  bool get _readingArchive => _usingBrowserReader && epubBook != null;
  Uri? _chapterUri;
  final _nativeDictionary = GlobalKey<NovelDictionarySelectionState>();
  bool _appIsActive = true;
  bool scrolled = false;
  double offset = 0;
  double maxOffset = 0;
  int? _epubChapterIndex;
  double? _epubChapterProgress;
  int? _epubCharacterCount;
  int? _currentEpubSpineIndex;
  int? _lastProjectedEpubSpineIndex;
  int? _lastProjectedOverallPermille;
  bool _epubExploring = false;
  bool _epubRestoring = false;
  bool _returnButtonHovered = false;
  bool _savedEpubPositionExists = false;
  int _savedEpubChapterIndex = 0;
  double _savedEpubChapterProgress = 0;
  int _savedEpubCharacterCount = 0;
  int? _savedEpubSpineIndex;
  int? _effectiveInitialEpubSpineIndex;
  int? _explorationTargetSpineIndex;
  double? _pendingSeekFraction;
  bool get _ttsSupported => !Platform.isLinux;

  final Stopwatch _readingStopwatch = Stopwatch();

  bool get _epubPositionLocked => _epubExploring || _epubRestoring;

  void _restartReadingStopwatch() {
    _readingStopwatch.reset();
    if (_appIsActive) _readingStopwatch.start();
  }

  void onScroll() {
    if (_scrollController.hasClients) {
      offset = _scrollController.offset;
      maxOffset = _scrollController.position.maxScrollExtent;
      _reportProgress(offset, maxOffset);
    }
  }

  void _reportProgress(
    double newOffset,
    double newMaxOffset, {
    int? epubChapterIndex,
    double? epubChapterProgress,
    int? epubCharacterCount,
    int? epubSpineIndex,
  }) {
    offset = newOffset;
    maxOffset = newMaxOffset;
    _epubChapterIndex = epubChapterIndex ?? _epubChapterIndex;
    _epubChapterProgress = epubChapterProgress ?? _epubChapterProgress;
    _epubCharacterCount = epubCharacterCount ?? _epubCharacterCount;
    final previousBookmarkChapterId = _activeBookmarkChapter().id;
    _currentEpubSpineIndex = epubSpineIndex ?? _currentEpubSpineIndex;
    final activeBookmarkChapter = _activeBookmarkChapter();
    if (activeBookmarkChapter.id != previousBookmarkChapterId && mounted) {
      setState(() {
        _isBookmarked = activeBookmarkChapter.isBookmarked ?? false;
      });
    }
    _pendingSeekFraction = null;
    if (!_isDisposed && !_rebuildDetail.isClosed) {
      _rebuildDetail.add(newOffset);
    }
    if (_epubPositionLocked) return;
    if (epubSpineIndex != null) {
      final overallProgress = newMaxOffset > 0
          ? (newOffset / newMaxOffset).clamp(0.0, 1.0).toDouble()
          : newOffset.clamp(0.0, 1.0).toDouble();
      final overallPermille = (overallProgress * 1000).round();
      if (_lastProjectedEpubSpineIndex != epubSpineIndex ||
          _lastProjectedOverallPermille != overallPermille) {
        _lastProjectedEpubSpineIndex = epubSpineIndex;
        _lastProjectedOverallPermille = overallPermille;
        unawaited(
          _readerController.updateEpubShortcutPosition(
            spineIndex: epubSpineIndex,
            overallProgress: overallProgress,
          ),
        );
      }
    }
    _trackStatsProgress();
    _progressPersistDebounce?.cancel();
    _progressPersistDebounce = Timer(const Duration(seconds: 2), () {
      if (!_isDisposed) {
        _persistProgress();
      }
    });
  }

  void _persistProgress() {
    if (_epubPositionLocked) return;
    unawaited(
      _readerController.setChapterOffset(
        offset,
        maxOffset,
        epubChapterIndex: _epubChapterIndex,
        epubChapterProgress: _epubChapterProgress,
        epubCharacterCount: _epubCharacterCount,
      ),
    );
  }

  /// Resolves this book's Chimahon identity and loads its stored statistics.
  Future<void> _initStatsTracker() async {
    final progress = _statsBookProgress();
    // A book with no Chimahon-representable identity cannot be persisted
    // against; tracking is disabled rather than writing rows that would be
    // dropped on the next sync.
    final novelId = progress == null
        ? null
        : const ChimahonNovelProgressAdapter().stableLocalIdOrNull(progress);
    if (novelId == null) return;
    final stored = await ImmersionStatsStorage.loadNovelStats(novelId);
    if (!mounted || _isDisposed) return;
    final tracker = NovelStatisticsTracker(
      novelId: novelId,
      initialStatistics: stored,
    );
    // Anchor at the restored position so the first tick does not credit the
    // whole book's offset as characters read in this session.
    tracker.start(_epubCharacterCount ?? 0);
    _statsTracker = tracker;
    _statsSheetRevision.value++;
  }

  /// Computes the book's total character count and the current chapter's end
  /// offset, both in Chimahon's explored-character space.
  void _updateStatsCharacterBounds(EpubNovel book) {
    final starts = epubCharacterStartsBySpine(book);
    var total = 0;
    for (final entry in book.chapters) {
      if (entry.isLinear) {
        total += chimahonChapterCharacterCount(entry.content);
      }
    }
    _statsTotalCharacters = total;

    final currentSpine =
        _currentEpubSpineIndex ??
        widget.initialEpubSpineIndex ??
        epubChapterSpineIndex(chapter);
    if (currentSpine == null) {
      _statsChapterEndCharacter = total;
      return;
    }
    // The chapter ends where the next linear spine item begins; the last
    // chapter ends at the book's total.
    final laterStarts = starts.entries
        .where((entry) => entry.key > currentSpine)
        .map((entry) => entry.value)
        .toList();
    _statsChapterEndCharacter = laterStarts.isEmpty
        ? total
        : laterStarts.reduce((a, b) => a < b ? a : b);
  }

  EpubBookProgress? _statsBookProgress() {
    final mangaId = chapter.mangaId;
    if (mangaId == null) return null;
    final archivePath = chapter.archivePath;
    final query = isar.epubBookProgress.filter().mangaIdEqualTo(mangaId);
    return archivePath == null || archivePath.isEmpty
        ? query.findFirstSync()
        : query.archivePathEqualTo(archivePath).findFirstSync();
  }

  /// Feeds the reader's absolute character position to the tracker.
  void _trackStatsProgress() {
    final tracker = _statsTracker;
    if (tracker == null) return;
    tracker.update(_epubCharacterCount ?? 0);
    if (_statsSheetOpen) _statsSheetRevision.value++;
  }

  bool _statsSheetOpen = false;

  /// Opens the immersion statistics sheet for this book.
  Future<void> _showStatsSheet() async {
    final tracker = _statsTracker;
    if (tracker == null) {
      // The book has no Chimahon-representable identity, so nothing can be
      // recorded against it.
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Statistics are unavailable for this book'),
        ),
      );
      return;
    }
    _trackStatsProgress();
    _statsSheetOpen = true;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => ValueListenableBuilder<int>(
        valueListenable: _statsSheetRevision,
        builder: (context, _, _) => NovelStatsSheet(
          tracker: tracker,
          currentCharacter: _epubCharacterCount ?? 0,
          totalCharacters: _statsTotalCharacters,
          chapterEndCharacter: _statsChapterEndCharacter,
          onToggleTracking: () {
            tracker.togglePause(_epubCharacterCount ?? 0);
            _statsSheetRevision.value++;
          },
        ),
      ),
    );
    _statsSheetOpen = false;
  }

  @override
  void dispose() {
    _isDisposed = true;
    HardwareKeyboard.instance.removeHandler(_handleHiddenEpubEscape);
    _readerSurface.pageHasKeyboardFocus.removeListener(_onReaderLayoutChanged);
    DictionaryLookupPopup.dismissActive();
    _readingStopwatch.stop();
    WidgetsBinding.instance.removeObserver(this);
    if (!_epubPositionLocked) {
      _persistProgress();
      unawaited(
        _readerController.setHistoryUpdate(
          elapsedSeconds: _readingStopwatch.elapsed.inSeconds,
        ),
      );
    }
    final statsTracker = _statsTracker;
    if (statsTracker != null) {
      statsTracker.stop(_epubCharacterCount ?? 0);
      unawaited(statsTracker.persist());
    }
    _statsSheetRevision.dispose();
    _scrollController.removeListener(onScroll);
    _scrollController.dispose();
    _progressPersistDebounce?.cancel();
    _rebuildDetail.close();
    _autoScroll.value = false;
    _autoScroll.dispose();
    _autoScrollPage.dispose();
    _readingLayout.removeListener(_onReaderLayoutChanged);
    _readingLayout.dispose();
    _keyboardFocusNode.dispose();
    _ttsIndexSub?.cancel();
    _ttsStateSub?.cancel();
    _ttsWordSub?.cancel();
    _ttsProgress.dispose();
    NovelTtsService.instance.stop();
    if (isDesktop) {
      setFullScreen(value: false);
    } else {
      restoreSystemUI();
    }
    discordRpc?.showIdleText();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _appIsActive = false;
      _readingStopwatch.stop();
      if (!_epubPositionLocked) _persistProgress();
      // Backgrounded time is not reading time, so close the tick window and
      // flush what has accumulated.
      final statsTracker = _statsTracker;
      if (statsTracker != null) {
        statsTracker.pause(_epubCharacterCount ?? 0);
        unawaited(statsTracker.persist());
      }
    } else if (state == AppLifecycleState.resumed) {
      _appIsActive = true;
      if (!_epubPositionLocked) _readingStopwatch.start();
      _statsTracker?.start(_epubCharacterCount ?? 0);
    }
  }

  late Chapter chapter = widget.chapter;
  EpubNovel? epubBook;

  final StreamController<double> _rebuildDetail =
      StreamController<double>.broadcast();

  /// Chimahon-compatible immersion statistics for this book.
  ///
  /// Created lazily in [initState] because it needs the persisted rows, which
  /// are loaded asynchronously; until then reader ticks are simply dropped.
  NovelStatisticsTracker? _statsTracker;

  /// Rebuilt while the statistics sheet is open so its values stay live.
  final ValueNotifier<int> _statsSheetRevision = ValueNotifier(0);

  /// Total characters in the whole book, for the time-to-finish projection.
  int _statsTotalCharacters = 0;

  /// Character offset at which the current chapter ends.
  int _statsChapterEndCharacter = 0;

  @override
  void initState() {
    super.initState();
    // Before anything that can fail, so the controller dispose() needs is
    // always there: this is the whole point of not leaving it lazy.
    _readerController = ref.read(
      novelReaderControllerProvider(chapter: chapter).notifier,
    );
    unawaited(_initStatsTracker());
    HardwareKeyboard.instance.addHandler(_handleHiddenEpubEscape);
    unawaited(ReaderOcrState.initialize());
    unawaited(ReaderLookupTriggerState.initialize());
    _readingLayout.addListener(_onReaderLayoutChanged);
    _readerSurface.pageHasKeyboardFocus.addListener(_onReaderLayoutChanged);
    WidgetsBinding.instance.addObserver(this);
    _savedEpubPositionExists = widget.initialEpubHasSavedPosition;
    _savedEpubChapterIndex = widget.initialEpubChapterIndex ?? 0;
    _savedEpubChapterProgress = widget.initialEpubChapterProgress ?? 0;
    _savedEpubCharacterCount = widget.initialEpubCharacterCount ?? 0;
    _effectiveInitialEpubSpineIndex = widget.initialEpubSpineIndex;
    _explorationTargetSpineIndex = widget.initialEpubSpineIndex;
    _epubExploring =
        widget.initialEpubSpineIndex != null &&
        _savedEpubPositionExists &&
        ref.read(novelShowReturnToSavedPositionButtonStateProvider);
    if (!_epubPositionLocked) _readingStopwatch.start();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollController.addListener(onScroll);
    });
    if (!isDesktop) SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersive);
    discordRpc?.showChapterDetails(ref, chapter);

    _ttsIndexSub = NovelTtsService.instance.paragraphIndexStream.listen((i) {
      _ttsProgress.value = (paragraph: i, wordStart: -1, wordEnd: -1);
      _scrollToTtsParagraph(i);
    });
    _ttsStateSub = NovelTtsService.instance.stateStream.listen((s) {
      if (s == TtsState.stopped) {
        if (_usingBrowserReader) {
          unawaited(_readerSurface.showPassage(null, speech: true));
        }
        _ttsProgress.value = (paragraph: -1, wordStart: -1, wordEnd: -1);
      }
    });
    _ttsWordSub = NovelTtsService.instance.wordProgressStream.listen((wp) {
      if (_usingBrowserReader && _showTts) {
        unawaited(
          _readerSurface.showPassage((
            paragraph: wp.paragraphIndex,
            start: wp.startOffset,
            end: wp.endOffset,
          ), speech: true),
        );
      }
      _ttsProgress.value = (
        paragraph: wp.paragraphIndex,
        wordStart: wp.startOffset,
        wordEnd: wp.endOffset,
      );
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_dictionaryPopupPrewarmed) return;
    _dictionaryPopupPrewarmed = true;
    unawaited(DictionaryLookupPopup.prewarm(context));
  }

  void _onReaderLayoutChanged() {
    if (mounted) setState(() {});
  }

  late bool _isBookmarked = _readerController.getChapterBookmarked();

  Chapter _activeBookmarkChapter() {
    final spineIndex =
        _currentEpubSpineIndex ??
        widget.initialEpubSpineIndex ??
        epubChapterSpineIndex(chapter);
    if (!_readingArchive || spineIndex == null) return chapter;
    return epubNavigationChapterForSpine(
          chapter.manga.value!.chapters.where(
            (candidate) => candidate.archivePath == chapter.archivePath,
          ),
          spineIndex,
        ) ??
        chapter;
  }

  void _toggleActiveBookmark() {
    if (_readerController.incognitoMode) return;
    final activeChapter = _activeBookmarkChapter();
    final nextValue = !(activeChapter.isBookmarked ?? false);
    activeChapter.isBookmarked = nextValue;
    unawaited(chapterRepository.save(activeChapter));
    setState(() => _isBookmarked = nextValue);
  }

  bool _isView = false;
  final _keyboardFocusNode = FocusNode();
  bool _showTts = false;
  late final _bookProfile = ReadingProfile.series(
    'novel',
    widget.chapter.mangaId,
  );
  NovelNotebook get _notebook => NovelNotebook(
    _bookProfile,
    archive: _readingArchive ? chapter.archivePath ?? epubBook?.name : null,
  );
  (String, String)? get _bookColors =>
      novelThemes[_bookProfile.get('theme', 'Default')];
  String? _annotated;
  bool _alignInitial = true;
  bool _alignPending = false;
  void _alignChapter() {
    if (_usingBrowserReader || !_alignInitial || _alignPending) return;
    _alignPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _alignPending = false;
      if (!mounted || !_scrollController.hasClients || !_alignInitial) return;
      if (widget.passage case final hit?) {
        _alignInitial = false;
        scrolled = true;
        _jumpToPassage(hit);
        return;
      }
      final fraction =
          widget.initialProgress ??
          double.tryParse(chapter.lastPageRead ?? '') ??
          0;
      if (fraction.isFinite && fraction > 0) {
        final target =
            _scrollController.position.maxScrollExtent *
            fraction.clamp(0.0, 1.0);
        if ((_scrollController.offset - target).abs() > .5) {
          _scrollController.jumpTo(target);
        }
      }
      if (!scrolled) {
        scrolled = true;
        if (_autoScroll.value) _alignInitial = false;
        _autoPagescroll();
      }
    });
  }

  void _jumpToPassage(BookHit hit) {
    if (hit.chapter != chapter.id) {
      context.pushReplacement(
        '/novelReaderView',
        extra: NovelReaderRouteArgs(chapterId: hit.chapter, passage: hit),
      );
      return;
    }
    final doc = _novelText;
    if (doc == null) return;
    final range = NovelNote(
      hit.chapter,
      '',
      hit.range,
      hit.quote,
      '',
      0,
    ).locate(doc);
    if (range == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('The chapter changed. Search for this passage again.'),
        ),
      );
      return;
    }
    _alignInitial = false;
    _autoScroll.value = false;
    setState(() {
      _showTts = false;
      _lastQuery = hit.quote;
      _updateMatch(range);
    });
    _revealText();
  }

  Future<void> _downloadSearch() async {
    final hits = await Navigator.push<BookHit>(
      context,
      MaterialPageRoute(
        builder: (_) => DownloadedBookSearch(
          current: chapter,
          text: _novelText!,
          chapters: isar.chapters
              .filter()
              .mangaIdEqualTo(chapter.mangaId)
              .findAllSync(),
        ),
      ),
    );
    if (mounted && hits != null) _jumpToPassage(hits);
  }

  Future<void> _addNote(String query, [NovelTextRange? exact]) async {
    final text = _novelText ??= NovelText(_currentHtmlContent!);
    final anchored =
        exact != null &&
        exact.paragraph >= 0 &&
        exact.paragraph < text.paragraphs.length &&
        exact.start >= 0 &&
        exact.end > exact.start &&
        exact.end <= text.paragraphs[exact.paragraph].length &&
        text.paragraphs[exact.paragraph].substring(exact.start, exact.end) ==
            query;
    final hit = anchored ? exact : await choosePassage(context, text, query);
    if (!mounted || hit == null) return;
    final quote = text.paragraphs[hit.paragraph].substring(hit.start, hit.end);
    final existing = _notebook.entries
        .where(
          (n) => (_readingArchive || n.chapter == chapter.id) && n.range == hit,
        )
        .firstOrNull;
    await editNote(
      context,
      _notebook,
      existing ??
          NovelNote(
            chapter.id!,
            _activeBookmarkChapter().name ?? '',
            hit,
            quote,
            '',
            0,
          ),
      existing: existing != null,
    );
    if (mounted) {
      setState(() {
        _annotated = null;
        _updateMatch(null);
      });
    }
  }

  Future<void> _notes() async {
    _novelText ??= NovelText(_currentHtmlContent!);
    final hit = await showModalBottomSheet<BookHit>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) {
          final entries = _notebook.entries;
          if (_readingArchive) {
            entries.sort((a, b) {
              final order = a.range.paragraph.compareTo(b.range.paragraph);
              return order == 0
                  ? a.range.start.compareTo(b.range.start)
                  : order;
            });
          }
          if (entries.isEmpty) {
            return const SafeArea(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Select a passage and choose Highlight to add a note.',
                ),
              ),
            );
          }
          return SafeArea(
            child: ListView.builder(
              itemCount: entries.length,
              itemBuilder: (ctx, i) {
                final note = entries[i];
                return ListTile(
                  leading: CircleAvatar(
                    radius: 10,
                    backgroundColor: _parseNovelReaderColor(
                      noteColors[note.color],
                    ),
                  ),
                  title: Text(
                    note.quote,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    [
                      note.label,
                      note.note,
                    ].where((v) => v.isNotEmpty).join(' · '),
                  ),
                  onTap: () => Navigator.pop(ctx, (
                    chapter: _readingArchive ? chapter.id! : note.chapter,
                    range: note.range,
                    quote: note.quote,
                  )),
                  trailing: IconButton(
                    tooltip: 'Edit highlight',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () async {
                      await editNote(ctx, _notebook, note, existing: true);
                      if (ctx.mounted) refresh(() {});
                    },
                  ),
                );
              },
            ),
          );
        },
      ),
    );
    if (!mounted) return;
    setState(() {
      _annotated = null;
      _updateMatch(null);
    });
    if (hit != null) _jumpToPassage(hit);
  }

  Future<void> _paragraphs() async {
    final doc = _novelText ??= NovelText(_currentHtmlContent!);
    if (doc.paragraphs.isEmpty) return;
    if (NovelTtsService.instance.state == TtsState.playing) {
      await NovelTtsService.instance.pause();
      if (!mounted) return;
    }
    final visible = _usingBrowserReader
        ? await _readerSurface.visiblePassage()
        : null;
    if (!mounted) return;
    final start =
        visible?.paragraph ??
        _match?.paragraph ??
        (maxOffset > 0
            ? (offset / maxOffset * (doc.paragraphs.length - 1)).round()
            : 0);
    _autoScroll.value = false;
    setState(() => _showTts = false);
    final style = TextStyle(
      fontSize:
          (ref.read(novelFontSizeStateProvider) + _bookProfile.get('size', 0))
              .clamp(10, 90)
              .toDouble(),
      height: ref.read(novelReaderLineHeightStateProvider),
      color: _parseNovelReaderColor(
        _bookColors?.$2 ?? ref.read(novelReaderTextColorStateProvider),
      ),
    );
    final bg = _parseNovelReaderColor(
      _bookColors?.$1 ?? ref.read(novelReaderThemeStateProvider),
    );
    final choice = await Navigator.push<NovelTextRange>(
      context,
      MaterialPageRoute(
        builder: (_) => ParagraphReader(
          profile: _bookProfile,
          initialOffset: visible?.offset ?? _match?.start ?? 0,
          text: doc,
          initial: start.clamp(0, doc.paragraphs.length - 1),
          background: bg,
          style: style,
          chapter: chapter,
          chapterUri: _chapterUri,
          book: epubBook,
          onHighlight: _addNote,
          backwards: _readingLayout.value.isVerticalWriting,
        ),
      ),
    );
    if (!mounted || choice == null) return;
    _jumpToPassage((
      chapter: chapter.id!,
      range: choice,
      quote: doc.paragraphs[choice.paragraph].substring(
        choice.start,
        choice.end,
      ),
    ));
  }

  Future<void> _showBookPreferences() async {
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => BookPreferences(profile: _bookProfile),
    );
    if (mounted) setState(() {});
  }

  void _configureSpeech() {
    final tts = NovelTtsService.instance;
    Map<String, String>? voice(String key) {
      final record = _bookProfile.get(key, const <dynamic, dynamic>{});
      return record.isEmpty ? null : record.cast<String, String>();
    }

    tts.pronunciations = _bookProfile.get('rules', '');
    tts.narratorVoice = voice('narrator');
    tts.dialogueVoice = voice('dialogue');
  }

  String? _currentHtmlContent;
  final _textAnchor = GlobalKey();
  NovelIllustrations? _illustrations;
  NovelText? _novelText;
  String? _searchHtml;
  String _lastQuery = '';
  bool _hideReadings = false;
  String? _withoutReadings;
  NovelTextRange? _match;

  String get _displayHtml => _annotated ??= _notebook.annotate(
    _readingArchive ? _currentHtmlContent! : _rawDisplayHtml,
    chapter.id,
    fullDocument: _readingArchive,
  );
  String get _rawDisplayHtml => _hideReadings
      ? (_withoutReadings ??= withoutNovelReadings(_currentHtmlContent!))
      : _currentHtmlContent!;

  void _updateMatch(NovelTextRange? match) {
    _match = match;
    if (_usingBrowserReader) {
      unawaited(_readerSurface.showPassage(match));
      return;
    }
    _searchHtml = match == null
        ? null
        : NovelText(_displayHtml).highlight(match);
  }

  Future<void> _searchChapter() async {
    final text = _novelText ??= NovelText(_currentHtmlContent!);
    _alignInitial = false;
    _autoScroll.value = false;
    final result =
        await showModalBottomSheet<({String query, NovelTextRange? match})>(
          context: context,
          useSafeArea: true,
          isScrollControlled: true,
          builder: (context) => FractionallySizedBox(
            heightFactor: .90,
            child: NovelChapterSearch(text: text, initial: _lastQuery),
          ),
        );
    if (!mounted || result == null || text != _novelText) return;
    setState(() {
      _lastQuery = result.query;
      if (result.match != null) _showTts = false;
      _updateMatch(result.match);
    });
    if (result.match != null) _revealText();
  }

  void _onReaderReady() {
    if (!mounted) return;
    if (_alignInitial && widget.passage != null) {
      _jumpToPassage(widget.passage!);
    } else if (_match != null) {
      unawaited(_readerSurface.showPassage(_match));
    }
    if (_alignInitial) {
      _alignInitial = false;
      if (_autoScroll.value) _autoPagescroll();
    }
  }

  void _onReaderFailure(String message) {
    if (!mounted || _browserError != null) return;
    setState(() {
      _browserError = message;
      _alignInitial = true;
      _epubExploring = false;
      _pendingSeekFraction = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Using the compatible novel layout.'),
        action: SnackBarAction(
          label: 'Retry',
          onPressed: () {
            if (mounted) setState(() => _browserError = null);
          },
        ),
      ),
    );
  }

  void _revealText() {
    if (_usingBrowserReader) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _textAnchor.currentContext;
      if (!mounted || target == null) return;
      unawaited(
        Scrollable.ensureVisible(
          target,
          alignment: .35,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        ),
      );
    });
  }

  final ValueNotifier<({int paragraph, int wordStart, int wordEnd})>
  _ttsProgress = ValueNotifier((paragraph: -1, wordStart: -1, wordEnd: -1));

  StreamSubscription<int>? _ttsIndexSub;
  StreamSubscription<TtsState>? _ttsStateSub;
  StreamSubscription<TtsWordProgress>? _ttsWordSub;

  double get pixelRatio => View.of(context).devicePixelRatio;

  Size get size => View.of(context).physicalSize / pixelRatio;

  Color _backgroundColor(BuildContext context) =>
      Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.9);

  void _setFullScreen({bool? value}) async {
    bool isFullScreen = value ?? ref.read(fullScreenReaderStateProvider);
    if (isDesktop) {
      isFullScreen = await windowManager.isFullScreen();
      setFullScreen(value: !isFullScreen);
    }
    if (mounted) {
      ref.read(fullScreenReaderStateProvider.notifier).set(!isFullScreen);
    }
  }

  late final _autoScroll = ValueNotifier(
    _readerController.autoScrollValues().$1,
  );
  late final _pageOffset = ValueNotifier(
    _readerController.autoScrollValues().$2,
  );
  late final _autoScrollPage = ValueNotifier(_autoScroll.value);
  void _autoPagescroll() async {
    for (int i = 0; i < 1; i++) {
      await Future.delayed(const Duration(milliseconds: 100));
      if (!_autoScroll.value) {
        return;
      }
      if (!mounted) return;
      if (_usingBrowserReader) {
        final moved = await _readerSurface.scrollBy(_pageOffset.value);
        if (moved == false && mounted) {
          _autoScroll.value = false;
          return;
        }
      } else if (_scrollController.hasClients) {
        final currentOffset = _scrollController.offset;
        final maxScroll = _scrollController.position.maxScrollExtent;

        if (!(currentOffset >= maxScroll)) {
          final newOffset = currentOffset + _pageOffset.value;
          _scrollController.animateTo(
            min(newOffset, maxScroll),
            duration: Duration(milliseconds: 100),
            curve: Curves.linear,
          );
        }
      }
    }
    _autoPagescroll();
  }

  void _scrollToTtsParagraph(int index) {
    if (!_showTts || NovelTtsService.instance.state == TtsState.stopped) return;
    if (_usingBrowserReader) {
      unawaited(
        _readerSurface.showPassage((
          paragraph: index,
          start: -1,
          end: -1,
        ), speech: true),
      );
    } else {
      _revealText();
    }
  }

  /// Goes to either next or previous chapter
  ///
  /// The [next] parameter determines the navigation direction:
  /// - `true` -> navigate to next chapter
  /// - `false` -> navigate to previous chapter
  ///
  /// If the reader is already at the first or last chapter (depending on
  /// the direction), the method returns without navigating.
  Future<void> _goToChapter(bool next) async {
    if (_chapterTransitionInProgress || !mounted) return;
    if (_readingArchive) {
      unawaited(_readerSurface.jumpToAdjacentChapter(next ? 1 : -1));
      return;
    }
    if (next && !_readerController.hasNextChapter) return;
    if (!next && !_readerController.hasPreviousChapter) return;
    final chapter = next
        ? _readerController.getNextChapter()
        : _readerController.getPrevChapter();
    // Moving on past a gap in the numbering asks first.
    _chapterTransitionInProgress = true;
    if (next &&
        !await confirmSkippingMissingChapters(
          context,
          _readerController,
          chapter,
        )) {
      _chapterTransitionInProgress = false;
      return;
    }
    if (!mounted) return;
    pushReplacementMangaReaderView(context: context, chapter: chapter);
  }

  void _goToEpubChapter(String chapterId) {
    final wanted = normalizeEpubReaderReference(chapterId);
    if (wanted.isEmpty) return;
    final target = epubBook?.chapters
        .where(
          (entry) =>
              normalizeEpubReaderReference(entry.path) == wanted ||
              normalizeEpubReaderReference(entry.href) == wanted,
        )
        .firstOrNull;
    if (target != null) {
      unawaited(
        _readerSurface.jumpToEpubSpine(
          target.spineIndex,
          isolateChapter: false,
        ),
      );
    }
  }

  void _initializeSavedEpubSpine(EpubNovel book) {
    if (_savedEpubSpineIndex == null) {
      final linearChapters = book.chapters
          .where((entry) => entry.isLinear)
          .toList();
      if (linearChapters.isEmpty) return;
      final index = _savedEpubChapterIndex.clamp(0, linearChapters.length - 1);
      _savedEpubSpineIndex = linearChapters[index].spineIndex;
    }
    if (_epubExploring &&
        _explorationTargetSpineIndex == _savedLogicalEpubSpineIndex()) {
      // A stale imported row can temporarily lack the projected percentage.
      // Treating the saved logical chapter as a preview would hide the return
      // control while keeping persistence locked, so resume the bookmark.
      _epubExploring = false;
      _effectiveInitialEpubSpineIndex = null;
      _explorationTargetSpineIndex = null;
      _restartReadingStopwatch();
    }
  }

  int? _savedLogicalEpubSpineIndex() {
    final book = epubBook;
    final saved = _savedEpubSpineIndex;
    if (book == null || saved == null) return saved;
    int? logical;
    for (final entry in book.chapters) {
      if (entry.spineIndex > saved) break;
      if (entry.isNavigationEntry) logical = entry.spineIndex;
    }
    return logical ?? saved;
  }

  bool _snapshotHasProgress(EpubReaderProgressSnapshot snapshot) {
    final overall = snapshot.maxOffset > 0
        ? snapshot.offset / snapshot.maxOffset
        : snapshot.offset;
    return overall > 0.000001 ||
        snapshot.chapterIndex > 0 ||
        snapshot.chapterProgress > 0.000001 ||
        snapshot.characterCount > 0;
  }

  void _writeEpubSnapshot(
    EpubReaderProgressSnapshot snapshot, {
    required bool updateSavedPosition,
  }) {
    final overall = snapshot.maxOffset > 0
        ? (snapshot.offset / snapshot.maxOffset).clamp(0.0, 1.0).toDouble()
        : snapshot.offset.clamp(0.0, 1.0).toDouble();
    unawaited(
      _readerController.setChapterOffset(
        snapshot.offset,
        snapshot.maxOffset,
        epubChapterIndex: snapshot.chapterIndex,
        epubChapterProgress: snapshot.chapterProgress,
        epubCharacterCount: snapshot.characterCount,
      ),
    );
    unawaited(
      _readerController.updateEpubShortcutPosition(
        spineIndex: snapshot.spineIndex,
        overallProgress: overall,
      ),
    );
    if (updateSavedPosition) {
      _savedEpubPositionExists = _snapshotHasProgress(snapshot);
      _savedEpubChapterIndex = snapshot.chapterIndex;
      _savedEpubChapterProgress = snapshot.chapterProgress;
      _savedEpubCharacterCount = snapshot.characterCount;
      _savedEpubSpineIndex = snapshot.spineIndex;
    }
  }

  Future<void> _selectEpubChapter(Chapter selected) async {
    if (!isEpubNavigationChapter(selected)) return;
    if (selected.lastPageRead?.isNotEmpty == true) {
      if (_epubExploring) await _returnToSavedEpubPosition();
      return;
    }
    final targetSpine = epubChapterSpineIndex(selected);
    if (targetSpine == null) return;
    if (_savedEpubPositionExists &&
        targetSpine == _savedLogicalEpubSpineIndex()) {
      if (_epubExploring) {
        await _returnToSavedEpubPosition();
      } else {
        await _readerSurface.jumpToBookmark(
          _savedEpubChapterIndex,
          _savedEpubChapterProgress,
        );
      }
      return;
    }

    if (!_epubExploring &&
        ref.read(novelShowReturnToSavedPositionButtonStateProvider)) {
      final snapshot = await _readerSurface.currentProgressSnapshot();
      if (!mounted || _isDisposed) return;
      if (snapshot != null && _snapshotHasProgress(snapshot)) {
        _progressPersistDebounce?.cancel();
        _writeEpubSnapshot(snapshot, updateSavedPosition: true);
        _readingStopwatch.stop();
        final elapsed = _readingStopwatch.elapsed.inSeconds;
        if (elapsed > 0) {
          unawaited(
            _readerController.setHistoryUpdate(elapsedSeconds: elapsed),
          );
        }
        _readingStopwatch.reset();
        _epubExploring = true;
      }
    }
    _explorationTargetSpineIndex = targetSpine;
    if (mounted) setState(() {});
    await _readerSurface.jumpToEpubSpine(targetSpine);
  }

  Future<void> _returnToSavedEpubPosition() async {
    if (!_epubExploring || _epubRestoring || !_savedEpubPositionExists) return;
    _progressPersistDebounce?.cancel();
    _epubRestoring = true;
    _epubChapterIndex = _savedEpubChapterIndex;
    _epubChapterProgress = _savedEpubChapterProgress;
    _epubCharacterCount = _savedEpubCharacterCount;
    if (mounted) setState(() {});
    EpubReaderProgressSnapshot? snapshot;
    try {
      await _readerSurface.jumpToBookmark(
        _savedEpubChapterIndex,
        _savedEpubChapterProgress,
      );
      await Future<void>.delayed(const Duration(milliseconds: 180));
      snapshot = await _readerSurface.currentProgressSnapshot();
    } catch (_) {
      if (mounted) {
        setState(() => _epubRestoring = false);
      }
      return;
    }
    if (!mounted || _isDisposed) return;
    if (snapshot != null) {
      offset = snapshot.offset;
      maxOffset = snapshot.maxOffset;
      _epubChapterIndex = snapshot.chapterIndex;
      _epubChapterProgress = snapshot.chapterProgress;
      _epubCharacterCount = snapshot.characterCount;
      _currentEpubSpineIndex = snapshot.spineIndex;
    }
    _epubExploring = false;
    _epubRestoring = false;
    _returnButtonHovered = false;
    _restartReadingStopwatch();
    if (mounted) setState(() {});
  }

  Future<void> _continueReadingAtPreviewPosition() async {
    if (!_epubExploring || _epubRestoring) return;
    final snapshot = await _readerSurface.currentProgressSnapshot();
    if (snapshot == null || !mounted || _isDisposed) return;
    _progressPersistDebounce?.cancel();
    _writeEpubSnapshot(snapshot, updateSavedPosition: true);
    try {
      await _readerSurface.clearLogicalChapterIsolation();
    } catch (_) {
      // The position tuple is already committed. The isolation class only
      // affects the temporary viewport padding, so leaving it is safe.
    }
    if (!mounted || _isDisposed) return;
    _epubExploring = false;
    _returnButtonHovered = false;
    _restartReadingStopwatch();
    if (mounted) setState(() {});
  }

  bool _hasAdjacentChapter(bool next) {
    final book = epubBook;
    if (book != null) {
      final current =
          _currentEpubSpineIndex ??
          widget.initialEpubSpineIndex ??
          epubChapterSpineIndex(chapter) ??
          0;
      return book.chapters.any(
        (entry) =>
            entry.isNavigationEntry &&
            (next ? entry.spineIndex > current : entry.spineIndex < current),
      );
    }
    return next
        ? _readerController.hasNextChapter
        : _readerController.hasPreviousChapter;
  }

  @override
  Widget build(BuildContext context) {
    final backgroundColor = ref.watch(backgroundColorStateProvider);
    final fullScreenReader = ref.watch(fullScreenReaderStateProvider);
    final readerTextColor = _parseNovelReaderColor(
      _bookColors?.$2 ?? ref.watch(novelReaderTextColorStateProvider),
    );
    final readerBackgroundColor = _parseNovelReaderColor(
      _bookColors?.$1 ?? ref.watch(novelReaderThemeStateProvider),
      fallback: const Color(0xFF292832),
    );
    ref.listen<bool>(novelShowReturnToSavedPositionButtonStateProvider, (
      previous,
      next,
    ) {
      if (previous == true && !next && _epubExploring) {
        unawaited(_continueReadingAtPreviewPosition());
      }
    });
    // The page turns its own pages for the horizontal keys, but only while it
    // has the keyboard: before it is clicked into, they reach the app.
    final delegateHorizontalPageKeysToChild =
        _usingBrowserReader && _readerSurface.pageHasKeyboardFocus.value;
    final reader =
        ReaderKeyboardHandler(
          onBack: () => _goBack(context),
          onFullScreen: () => _setFullScreen(),
          onToggleUI: _isViewFunction,
          onShowShortcuts: () => showReaderShortcuts(
            context,
            isReverseHorizontal:
                _usingBrowserReader && _readingLayout.value.isVerticalWriting,
            zoom: false,
            bindings: ref.read(keyBindingsStateProvider),
          ),
          onPreviousPage: () => _onBtnTapped(-100),
          onNextPage: () => _onBtnTapped(100),
          onNextChapter: () => _goToChapter(true),
          bindings: ref.watch(keyBindingsStateProvider),
          onPreviousChapter: () => _goToChapter(false),
          onLookupTrigger: (event) {
            if (!readerLookupTriggerMatchesKey(
              ReaderLookupTriggerState.trigger.value,
              event,
            )) {
              return false;
            }
            if (!_usingBrowserReader) {
              return _nativeDictionary.currentState?.shiftLookup(
                    event is KeyDownEvent,
                  ) ??
                  false;
            }
            unawaited(
              _readerSurface.setShiftLookupActive(event is KeyDownEvent),
            );
            return true;
          },
          pageKeysNavigatePages: true,
          delegateHorizontalPageKeysToChild: delegateHorizontalPageKeysToChild,
        ).wrapWithKeyboardListener(
          isReverseHorizontal:
              _usingBrowserReader && _readingLayout.value.isVerticalWriting,
          child: NotificationListener<ScrollMetricsNotification>(
            onNotification: (notification) {
              if (notification.depth == 0) _alignChapter();
              return false;
            },
            child: NotificationListener<UserScrollNotification>(
              onNotification: (notification) {
                if (notification.direction != ScrollDirection.idle) {
                  _alignInitial = false;
                }
                if (notification.direction == ScrollDirection.idle) {
                  if (_isView) {
                    _isViewFunction();
                  }
                }
                return true;
              },
              child: Material(
                color: readerBackgroundColor,
                child: SafeArea(
                  top: !fullScreenReader,
                  bottom: false,
                  child: widget.result.when(
                    data: (data) {
                      epubBook = data.$2;
                      if (_readingArchive) {
                        _initializeSavedEpubSpine(epubBook!);
                        _updateStatsCharacterBounds(epubBook!);
                      }
                      final renderedHtml =
                          data.$2 != null && !_usingBrowserReader
                          ? selectEpubLogicalSectionContent(
                              data.$2!,
                              epubChapterSpineIndex(chapter),
                            )
                          : data.$1;
                      if (_currentHtmlContent != renderedHtml) {
                        if (!_readerController.incognitoMode &&
                            chapter.id != null) {
                          final minutes = readingMinutes(renderedHtml);
                          unawaited(
                            _bookProfile.set('minutes.${chapter.id}', minutes),
                          );
                        }
                        _currentHtmlContent = renderedHtml;
                        _hideReadings = _bookProfile.get('hideReadings', false);
                        _annotated = null;
                        _novelText = _readingArchive
                            ? null
                            : NovelText(renderedHtml);
                        _chapterUri = null;
                        if (epubBook == null) {
                          final manga = chapter.manga.value;
                          final base =
                              getSource(
                                manga?.lang ?? '',
                                manga?.source ?? '',
                                manga?.sourceId,
                              )?.baseUrl ??
                              '';
                          _chapterUri = Uri.tryParse(
                            resolveSourceUrl(
                              baseUrl: base,
                              url: chapter.url ?? '',
                            ),
                          );
                        }
                        _match = null;
                        _searchHtml = null;
                        _withoutReadings = null;
                        _illustrations = null;
                      }
                      if (renderedHtml.contains('<img')) {
                        _illustrations ??= _loadIllustrations(renderedHtml);
                      }
                      final chapterCharacterCount = _readingArchive
                          ? _statsTotalCharacters
                          : chimahonChapterCharacterCount(renderedHtml);
                      return Stack(
                        children: [
                          Column(
                            children: [
                              Flexible(
                                child: Builder(
                                  builder: (context) {
                                    final padding = ref.watch(
                                      novelReaderPaddingStateProvider,
                                    );
                                    final lineHeight = ref.watch(
                                      novelReaderLineHeightStateProvider,
                                    );
                                    final textAlign = ref.watch(
                                      novelTextAlignStateProvider,
                                    );
                                    final paragraphSpacing = ref.watch(
                                      novelReaderParagraphSpacingStateProvider,
                                    );
                                    final String customBackgroundColor =
                                        _bookColors?.$1 ??
                                        ref.watch(
                                          novelReaderThemeStateProvider,
                                        );
                                    final String customTextColor =
                                        _bookColors?.$2 ??
                                        ref.watch(
                                          novelReaderTextColorStateProvider,
                                        );

                                    TextAlign getTextAlign() {
                                      switch (textAlign) {
                                        case NovelTextAlign.left:
                                          return TextAlign.left;
                                        case NovelTextAlign.center:
                                          return TextAlign.center;
                                        case NovelTextAlign.right:
                                          return TextAlign.right;
                                        case NovelTextAlign.block:
                                          return TextAlign.justify;
                                      }
                                    }

                                    _alignChapter();
                                    return Consumer(
                                      builder: (context, ref, _) {
                                        final fontSize =
                                            (ref.watch(
                                                      novelFontSizeStateProvider,
                                                    ) +
                                                    _bookProfile.get('size', 0))
                                                .clamp(4, 120);
                                        final fontKey = ref.watch(
                                          novelFontFamilyStateProvider,
                                        );
                                        // "Default" is the font picked in Appearance.
                                        final fontFamily =
                                            resolveNovelFontFamily(fontKey) ??
                                            ref.watch(
                                              appFontFamilyProvider.select(
                                                (t) => t.$2,
                                              ),
                                            );
                                        unawaited(
                                          ensureNovelCustomFontLoaded(fontKey),
                                        );
                                        final usePageTapZones = ref.watch(
                                          novelTapToScrollStateProvider,
                                        );
                                        if (_usingBrowserReader) {
                                          return ValueListenableBuilder<
                                            EpubReadingLayout
                                          >(
                                            valueListenable: _readingLayout,
                                            builder: (context, layout, _) {
                                              return HoshiNovelReader(
                                                controller: _readerSurface,
                                                chapter: chapter,
                                                html: _displayHtml,
                                                book: data.$2,
                                                chapterUri: _chapterUri,
                                                hideReadings: _hideReadings,
                                                onReady: _onReaderReady,
                                                onFailure: _onReaderFailure,
                                                onHighlight: _addNote,
                                                onIllustration: (key) =>
                                                    _illustrations?.open(
                                                      context,
                                                      key,
                                                    ),
                                                backgroundColor:
                                                    customBackgroundColor,
                                                textColor: customTextColor,
                                                fontSize: fontSize.toDouble(),
                                                customFontKey: fontKey,
                                                lineHeight: lineHeight,
                                                padding: padding.toDouble(),
                                                textAlign: switch (textAlign) {
                                                  NovelTextAlign.left => 'left',
                                                  NovelTextAlign.center =>
                                                    'center',
                                                  NovelTextAlign.right =>
                                                    'right',
                                                  NovelTextAlign.block =>
                                                    'justify',
                                                },
                                                initialProgress:
                                                    widget.initialProgress ??
                                                    double.tryParse(
                                                      chapter.lastPageRead ??
                                                          '0',
                                                    ) ??
                                                    0,
                                                initialChapterIndex: widget
                                                    .initialEpubChapterIndex,
                                                initialChapterProgress: widget
                                                    .initialEpubChapterProgress,
                                                initialSpineIndex:
                                                    _effectiveInitialEpubSpineIndex,
                                                previewSpineIndex:
                                                    _epubExploring
                                                    ? _explorationTargetSpineIndex
                                                    : null,
                                                tapToScroll: usePageTapZones,
                                                paragraphSpacing:
                                                    paragraphSpacing,
                                                layout: layout,
                                                onProgress:
                                                    (
                                                      newOffset,
                                                      newMaxOffset,
                                                      chapterIndex,
                                                      chapterProgress,
                                                      characterCount,
                                                      spineIndex,
                                                    ) {
                                                      if (!_readingArchive) {
                                                        _reportProgress(
                                                          newOffset,
                                                          newMaxOffset,
                                                        );
                                                        return;
                                                      }
                                                      _reportProgress(
                                                        newOffset,
                                                        newMaxOffset,
                                                        epubChapterIndex:
                                                            chapterIndex,
                                                        epubChapterProgress:
                                                            chapterProgress,
                                                        epubCharacterCount:
                                                            characterCount,
                                                        epubSpineIndex:
                                                            spineIndex,
                                                      );
                                                    },
                                                onReaderTap:
                                                    (
                                                      position,
                                                      viewport,
                                                    ) => _handleReaderTap(
                                                      position,
                                                      viewport,
                                                      usePageTapZones,
                                                      reverseHorizontal: layout
                                                          .isVerticalWriting,
                                                    ),
                                                onBackRequested: () =>
                                                    _goBack(context),
                                                onChapterRequested:
                                                    (direction) => _goToChapter(
                                                      direction > 0,
                                                    ),
                                                onChapterLinkRequested:
                                                    _goToEpubChapter,
                                              );
                                            },
                                          );
                                        }
                                        return Scrollbar(
                                          controller: _scrollController,
                                          interactive: true,
                                          child: LayoutBuilder(
                                            builder: (context, constraints) {
                                              void handleTap(Offset global) {
                                                final viewport =
                                                    context.findRenderObject()
                                                        as RenderBox;
                                                _handleReaderTap(
                                                  viewport.globalToLocal(
                                                    global,
                                                  ),
                                                  constraints.biggest,
                                                  usePageTapZones,
                                                );
                                              }

                                              return GestureDetector(
                                                behavior:
                                                    HitTestBehavior.translucent,
                                                onTapUp: (details) =>
                                                    _handleReaderTap(
                                                      details.localPosition,
                                                      constraints.biggest,
                                                      usePageTapZones,
                                                    ),
                                                child: CustomScrollView(
                                                  controller: _scrollController,
                                                  physics:
                                                      const BouncingScrollPhysics(),
                                                  slivers: [
                                                    SliverToBoxAdapter(
                                                      child: ValueListenableBuilder<({int paragraph, int wordStart, int wordEnd})>(
                                                        valueListenable:
                                                            _ttsProgress,
                                                        builder: (context, tts, _) {
                                                          String htmlData =
                                                              _searchHtml ??
                                                              _displayHtml;
                                                          if (_showTts &&
                                                              tts.paragraph >=
                                                                  0) {
                                                            final result = NovelTtsService
                                                                .instance
                                                                .highlightHtml(
                                                                  _displayHtml,
                                                                  tts.paragraph,
                                                                  wordStart: tts
                                                                      .wordStart,
                                                                  wordEnd: tts
                                                                      .wordEnd,
                                                                );
                                                            htmlData =
                                                                result.$1;
                                                          }
                                                          return NovelDictionarySelection(
                                                            key:
                                                                _nativeDictionary,
                                                            onReaderTap:
                                                                handleTap,
                                                            chapterUri:
                                                                _chapterUri,
                                                            book: epubBook,
                                                            chapter: chapter,
                                                            text: _novelText,
                                                            onHighlight:
                                                                _addNote,
                                                            contextFor: (query) async {
                                                              final doc =
                                                                  _novelText!;
                                                              if (doc
                                                                      .find(
                                                                        query,
                                                                      )
                                                                      .length <
                                                                  2) {
                                                                return doc
                                                                    .sentenceFor(
                                                                      query,
                                                                    );
                                                              }
                                                              final hit =
                                                                  await choosePassage(
                                                                    context,
                                                                    doc,
                                                                    query,
                                                                  );
                                                              return hit == null
                                                                  ? null
                                                                  : doc.sentenceAt(
                                                                      hit,
                                                                    );
                                                            },
                                                            child: Html(
                                                              data: htmlData,
                                                              style: {
                                                                "body": Style(
                                                                  fontFamily:
                                                                      fontFamily,
                                                                  fontSize:
                                                                      FontSize(
                                                                        fontSize
                                                                            .toDouble(),
                                                                      ),
                                                                  color: _parseNovelReaderColor(
                                                                    customTextColor,
                                                                    fallback:
                                                                        Colors
                                                                            .white,
                                                                  ),
                                                                  backgroundColor: _parseNovelReaderColor(
                                                                    customBackgroundColor,
                                                                    fallback:
                                                                        const Color(
                                                                          0xFF292832,
                                                                        ),
                                                                  ),
                                                                  margin:
                                                                      Margins
                                                                          .zero,
                                                                  padding:
                                                                      HtmlPaddings.all(
                                                                        padding
                                                                            .toDouble(),
                                                                      ),
                                                                  lineHeight:
                                                                      LineHeight(
                                                                        lineHeight,
                                                                      ),
                                                                  textAlign:
                                                                      getTextAlign(),
                                                                ),
                                                                "p": Style(
                                                                  fontFamily:
                                                                      fontFamily,
                                                                  margin: Margins.only(
                                                                    bottom:
                                                                        fontSize *
                                                                        paragraphSpacing,
                                                                  ),
                                                                  fontSize:
                                                                      FontSize(
                                                                        fontSize
                                                                            .toDouble(),
                                                                      ),
                                                                  lineHeight:
                                                                      LineHeight(
                                                                        lineHeight,
                                                                      ),
                                                                  textAlign:
                                                                      getTextAlign(),
                                                                ),
                                                                "div": Style(
                                                                  fontFamily:
                                                                      fontFamily,
                                                                  fontSize:
                                                                      FontSize(
                                                                        fontSize
                                                                            .toDouble(),
                                                                      ),
                                                                  lineHeight:
                                                                      LineHeight(
                                                                        lineHeight,
                                                                      ),
                                                                  textAlign:
                                                                      getTextAlign(),
                                                                ),
                                                                "span": Style(
                                                                  fontFamily:
                                                                      fontFamily,
                                                                  fontSize:
                                                                      FontSize(
                                                                        fontSize
                                                                            .toDouble(),
                                                                      ),
                                                                  lineHeight:
                                                                      LineHeight(
                                                                        lineHeight,
                                                                      ),
                                                                ),
                                                                "h1, h2, h3, h4, h5, h6": Style(
                                                                  color: _parseNovelReaderColor(
                                                                    customTextColor,
                                                                    fallback:
                                                                        Colors
                                                                            .white,
                                                                  ),
                                                                  lineHeight:
                                                                      LineHeight(
                                                                        lineHeight,
                                                                      ),
                                                                  textAlign:
                                                                      getTextAlign(),
                                                                ),
                                                                "a": Style(
                                                                  color: Colors
                                                                      .blue,
                                                                  textDecoration:
                                                                      TextDecoration
                                                                          .underline,
                                                                ),
                                                                "img": Style(
                                                                  width: Width(
                                                                    100,
                                                                    Unit.percent,
                                                                  ),
                                                                  height:
                                                                      Height.auto(),
                                                                ),
                                                                "table": Style(
                                                                  border: Border.all(
                                                                    color: Colors
                                                                        .grey,
                                                                    width: 1,
                                                                  ),
                                                                  margin:
                                                                      Margins.symmetric(
                                                                        vertical:
                                                                            10,
                                                                      ),
                                                                ),
                                                                "td, th": Style(
                                                                  border: Border.all(
                                                                    color: Colors
                                                                        .grey,
                                                                    width: 0.5,
                                                                  ),
                                                                  padding:
                                                                      HtmlPaddings.all(
                                                                        8,
                                                                      ),
                                                                ),
                                                                "th": Style(
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .bold,
                                                                  backgroundColor: Colors
                                                                      .grey
                                                                      .withValues(
                                                                        alpha:
                                                                            0.2,
                                                                      ),
                                                                ),
                                                                "blockquote": Style(
                                                                  border: Border(
                                                                    left: BorderSide(
                                                                      color: Colors
                                                                          .grey,
                                                                      width: 4,
                                                                    ),
                                                                  ),
                                                                  padding:
                                                                      HtmlPaddings.only(
                                                                        left:
                                                                            15,
                                                                      ),
                                                                  margin:
                                                                      Margins.symmetric(
                                                                        vertical:
                                                                            10,
                                                                      ),
                                                                  fontStyle:
                                                                      FontStyle
                                                                          .italic,
                                                                ),
                                                                "pre, code": Style(
                                                                  backgroundColor: Colors
                                                                      .grey
                                                                      .withValues(
                                                                        alpha:
                                                                            0.2,
                                                                      ),
                                                                  padding:
                                                                      HtmlPaddings.all(
                                                                        8,
                                                                      ),
                                                                  fontFamily: 'monospace',
                                                                ),
                                                                "hr": Style(
                                                                  margin:
                                                                      Margins.symmetric(
                                                                        vertical:
                                                                            20,
                                                                      ),
                                                                ),
                                                                "[data-novel-match]": Style(
                                                                  color: Colors
                                                                      .black,
                                                                  backgroundColor:
                                                                      Colors
                                                                          .amber
                                                                          .shade200,
                                                                ),
                                                                "[data-tts-active]": Style(
                                                                  backgroundColor:
                                                                      Theme.of(
                                                                        context,
                                                                      ).colorScheme.primary.withValues(
                                                                        alpha:
                                                                            .10,
                                                                      ),
                                                                ),
                                                                if (_showTts &&
                                                                    tts.paragraph >=
                                                                        0)
                                                                  "[data-tts-word]": Style(
                                                                    backgroundColor:
                                                                        Theme.of(
                                                                          context,
                                                                        ).colorScheme.primary.withValues(
                                                                          alpha:
                                                                              0.35,
                                                                        ),
                                                                    textDecoration:
                                                                        TextDecoration
                                                                            .underline,
                                                                    textDecorationColor:
                                                                        Theme.of(
                                                                          context,
                                                                        ).colorScheme.primary,
                                                                  ),
                                                              },
                                                              extensions: [
                                                                novelRubyExtension(
                                                                  _textAnchor,
                                                                ),
                                                                TagExtension(
                                                                  tagsToExtend:
                                                                      const {
                                                                        'img',
                                                                      },
                                                                  builder: (ext) =>
                                                                      _illustrations?.inline(
                                                                        context,
                                                                        ext.node
                                                                            as dom.Element,
                                                                      ) ??
                                                                      const SizedBox.shrink(),
                                                                ),
                                                                TagExtension(
                                                                  tagsToExtend:
                                                                      const {
                                                                        'novel-position',
                                                                      },
                                                                  builder: (_) =>
                                                                      SizedBox(
                                                                        key:
                                                                            _textAnchor,
                                                                        width:
                                                                            0,
                                                                        height:
                                                                            1,
                                                                      ),
                                                                ),
                                                              ],
                                                              onLinkTap:
                                                                  (
                                                                    url,
                                                                    attributes,
                                                                    element,
                                                                  ) {
                                                                    if (url !=
                                                                        null) {
                                                                      context.push(
                                                                        "/mangawebview",
                                                                        extra: {
                                                                          'url':
                                                                              url,
                                                                          'title':
                                                                              url,
                                                                        },
                                                                      );
                                                                    }
                                                                  },
                                                            ),
                                                          );
                                                        },
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              );
                                            },
                                          ),
                                        );
                                      },
                                    );
                                  },
                                ),
                              ),
                              if (ref.watch(
                                novelShowScrollPercentageStateProvider,
                              ))
                                StreamBuilder(
                                  stream: _rebuildDetail.stream,
                                  builder: (context, _) => Container(
                                    alignment: AlignmentDirectional.centerEnd,
                                    padding:
                                        const EdgeInsetsDirectional.fromSTEB(
                                          12,
                                          4,
                                          16,
                                          6,
                                        ),
                                    color: readerBackgroundColor,
                                    child: Text(
                                      formatNovelReaderProgress(
                                        progress: maxOffset > 0
                                            ? offset / maxOffset
                                            : 0,
                                        totalCharacterCount:
                                            chapterCharacterCount,
                                        exactCharacterCount: _readingArchive
                                            ? _epubCharacterCount ??
                                                  widget
                                                      .initialEpubCharacterCount
                                            : null,
                                      ),
                                      maxLines: 1,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelMedium
                                          ?.copyWith(
                                            color: readerTextColor.withValues(
                                              alpha: .72,
                                            ),
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          _appBar(),
                          _bottomBar(backgroundColor),
                          if (isDesktop && !_isView)
                            Positioned(
                              left: 4,
                              bottom: 0,
                              child: IconButton(
                                tooltip: 'Show reader controls',
                                color: readerTextColor.withValues(alpha: .64),
                                onPressed: _isViewFunction,
                                icon: const Icon(Icons.tune_rounded, size: 19),
                              ),
                            ),
                          ReaderAutoScrollButton(
                            isContinuousMode: true,
                            isUiVisible: _isView,
                            autoScrollPage: _autoScrollPage,
                            autoScroll: _autoScroll,
                            onToggle: () {
                              _autoPagescroll();
                              _autoScroll.value = !_autoScroll.value;
                            },
                          ),
                          // Recovery must remain available while the reader chrome
                          // is hidden; `_isView` only adjusts the safe padding.
                          if (_usingBrowserReader && _epubExploring)
                            _buildReturnToSavedPositionOverlay(),
                          if (_ttsSupported &&
                              _showTts &&
                              _currentHtmlContent != null)
                            Positioned(
                              bottom: _isView ? 145 : 0,
                              left: 0,
                              right: 0,
                              child: TtsPlayerBar(
                                htmlContent: _currentHtmlContent!,
                                onClose: () {
                                  if (mounted) {
                                    setState(() => _showTts = false);
                                  }
                                },
                              ),
                            ),
                        ],
                      );
                    },
                    loading: () => ColoredBox(
                      color: readerBackgroundColor,
                      child: const Center(child: CircularProgressIndicator()),
                    ),
                    error: (err, stack) {
                      if (widget.result.isRefreshing ||
                          widget.result.isReloading) {
                        return scaffoldWith(
                          context,
                          const Center(child: CircularProgressIndicator()),
                        );
                      }
                      return scaffoldWith(
                        context,
                        ExtensionErrorState(
                          error: err,
                          onRetry: () => ref.invalidate(
                            getHtmlContentProvider(chapter: widget.chapter),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
          focusNode: _keyboardFocusNode,
        );
    return VolumePageTurns(
      onTurn: (forward) => _onBtnTapped(forward ? 100 : -100),
      child: reader,
    );
  }

  Widget scaffoldWith(
    BuildContext context,
    Widget body, {
    bool restoreUi = false,
  }) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text(''),
        leading: BackButton(
          onPressed: () {
            if (restoreUi) {
              restoreSystemUI();
            }
            Navigator.of(context).pop();
          },
        ),
      ),
      body: body,
    );
  }

  void _goBack(BuildContext context) {
    if (_backNavigationInProgress) return;
    _backNavigationInProgress = true;
    restoreSystemUI();
    Navigator.pop(context);
  }

  /// The embedded EPUB renderer can retain platform focus while its controls
  /// are hidden. Route that hardware fallback through the shared back action;
  /// returning true prevents the app-level focus handler seeing it again.
  bool _handleHiddenEpubEscape(KeyEvent event) {
    if (!_usingBrowserReader || _isView || event is! KeyDownEvent) return false;
    if (event.logicalKey != LogicalKeyboardKey.escape) return false;
    final focusContext = _keyboardFocusNode.context;
    return focusContext != null && DesktopBackNavigation.invoke(focusContext);
  }

  void _onBtnTapped(double value) {
    if (_usingBrowserReader) {
      unawaited(() async {
        final moved = await _readerSurface.scrollPage(value.sign.toInt());
        // EPUB shortcuts live in one document. Web novels load a new chapter.
        if (moved == false && mounted && epubBook == null) {
          await _goToChapter(value > 0);
        }
      }());
      return;
    }
    if (!_scrollController.hasClients) return;
    final currentOffset = _scrollController.offset;
    final maxScroll = _scrollController.position.maxScrollExtent;

    final newOffset = currentOffset + value;
    _scrollController.animateTo(
      min(newOffset, maxScroll),
      duration: Duration(milliseconds: 100),
      curve: Curves.linear,
    );
  }

  void _handleReaderTap(
    Offset position,
    Size viewport,
    bool usePageTapZones, {
    bool reverseHorizontal = false,
  }) {
    switch (novelReaderTapActionForPosition(
      position: position,
      viewport: viewport,
      usePageTapZones: usePageTapZones,
      reverseHorizontal: reverseHorizontal,
    )) {
      case NovelReaderTapAction.previousPage:
        _onBtnTapped(-100);
      case NovelReaderTapAction.toggleUi:
        _isViewFunction();
      case NovelReaderTapAction.nextPage:
        _onBtnTapped(100);
    }
  }

  Widget _buildReturnToSavedPositionOverlay() {
    final target = _explorationTargetSpineIndex;
    final saved = _savedLogicalEpubSpineIndex();
    if (target == null || saved == null || target == saved) {
      return const SizedBox.shrink();
    }
    final layout = _readingLayout.value;
    final edge = epubReturnButtonEdgeFor(
      layout: layout,
      targetAfterSavedPosition: target > saved,
    );
    final alignment = switch (edge) {
      EpubReturnButtonEdge.top => Alignment.topCenter,
      EpubReturnButtonEdge.bottom => Alignment.bottomCenter,
      EpubReturnButtonEdge.left => Alignment.centerLeft,
      EpubReturnButtonEdge.right => Alignment.centerRight,
    };
    final arrow = switch (edge) {
      EpubReturnButtonEdge.top => Icons.arrow_upward_rounded,
      EpubReturnButtonEdge.bottom => Icons.arrow_downward_rounded,
      EpubReturnButtonEdge.left => Icons.arrow_back_rounded,
      EpubReturnButtonEdge.right => Icons.arrow_forward_rounded,
    };
    final chromePadding = EdgeInsets.only(
      top: edge == EpubReturnButtonEdge.top ? (_isView ? 88 : 16) : 16,
      bottom: edge == EpubReturnButtonEdge.bottom
          ? (_isView ? 156 : (_showTts ? 76 : 16))
          : 16,
      left: 16,
      right: 16,
    );
    final theme = Theme.of(context);
    final dismissButton = AnimatedOpacity(
      opacity: _returnButtonHovered ? 1 : 0,
      duration: const Duration(milliseconds: 140),
      child: IgnorePointer(
        ignoring: !_returnButtonHovered,
        child: Material(
          color: theme.colorScheme.surfaceContainerHighest,
          elevation: 4,
          shape: const CircleBorder(),
          child: IconButton(
            tooltip: 'Continue reading here',
            onPressed: _continueReadingAtPreviewPosition,
            icon: const Icon(Icons.close_rounded, size: 16),
            constraints: const BoxConstraints.tightFor(width: 30, height: 30),
            padding: EdgeInsets.zero,
          ),
        ),
      ),
    );
    final returnButton = FloatingActionButton(
      heroTag: null,
      tooltip: 'Jump to current reading position',
      onPressed: _epubRestoring ? null : _returnToSavedEpubPosition,
      backgroundColor: theme.colorScheme.primary,
      foregroundColor: theme.colorScheme.onPrimary,
      child: _epubRestoring
          ? SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: theme.colorScheme.onPrimary,
              ),
            )
          : Icon(arrow),
    );
    final controls = layout == EpubReadingLayout.horizontalContinuous
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [dismissButton, const SizedBox(width: 8), returnButton],
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            children: [returnButton, const SizedBox(height: 6), dismissButton],
          );

    return Positioned.fill(
      child: SafeArea(
        child: Padding(
          padding: chromePadding,
          child: Align(
            alignment: alignment,
            child: MouseRegion(
              onEnter: (_) {
                if (mounted) setState(() => _returnButtonHovered = true);
              },
              onExit: (_) {
                if (mounted) setState(() => _returnButtonHovered = false);
              },
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: controls,
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _setLayout({bool? vertical, bool? paged}) {
    final current = _readingLayout.value;
    final next = EpubReadingLayout.fromAxes(
      vertical: vertical ?? current.isVerticalWriting,
      paged: paged ?? current.isPaged,
    );
    _readingLayout.value = next;
    ref.read(novelEpubReadingLayoutStateProvider.notifier).set(next.index);
  }

  Widget _appBar() {
    final activeChapter = _activeBookmarkChapter();
    return ReaderAppBar(
      chapter: activeChapter,
      mangaName: _readerController.getMangaName(),
      chapterTitle: activeChapter.name ?? _readerController.getChapterTitle(),
      isVisible: _isView,
      isBookmarked: _isBookmarked,
      backgroundColor: _backgroundColor,
      onBackPressed: () => _goBack(context),
      onBookmarkPressed: _toggleActiveBookmark,
      onChapterSelected: _readingArchive ? _selectEpubChapter : null,
      onStatsPressed: _showStatsSheet,
      extraActions: [
        if (_usingBrowserReader) ...[
          ShioriMenuItem(
            label: 'Vertical writing',
            checked: _readingLayout.value.isVerticalWriting,
            onSelected: () =>
                _setLayout(vertical: !_readingLayout.value.isVerticalWriting),
          ),
          ShioriMenuItem(
            label: 'Paged reading',
            checked: _readingLayout.value.isPaged,
            onSelected: () => _setLayout(paged: !_readingLayout.value.isPaged),
          ),
        ],
        ShioriMenuItem(
          label: 'Dictionary settings',
          icon: Icons.menu_book_outlined,
          onSelected: () => context.push('/dictionaryPopup'),
        ),
        if (_browserError != null)
          ShioriMenuItem(
            label: 'Retry browser reader',
            icon: Icons.refresh,
            onSelected: () => setState(() => _browserError = null),
          ),
        ShioriMenuItem(
          label: 'Book preferences',
          icon: Icons.palette_outlined,
          onSelected: _showBookPreferences,
        ),
        if (_novelText != null && epubBook == null) ...[
          ShioriMenuItem(
            label: 'Search downloads',
            icon: Icons.manage_search,
            onSelected: _downloadSearch,
          ),
        ],
        if (_illustrations?.isNotEmpty ?? false)
          ShioriMenuItem(
            label: 'Illustrations',
            icon: Icons.photo_library_outlined,
            onSelected: () => _illustrations?.browse(context),
          ),
        if (_readingArchive || _novelText != null) ...[
          ShioriMenuItem(
            label: 'Highlights and notes',
            icon: Icons.edit_note,
            onSelected: _notes,
          ),
        ],
        if (_readingArchive || (_novelText?.paragraphs.isNotEmpty ?? false))
          ShioriMenuItem(
            label: 'Paragraphs and audio',
            icon: Icons.headphones,
            onSelected: _paragraphs,
          ),
        if (_readingArchive || (_novelText?.paragraphs.isNotEmpty ?? false))
          ShioriMenuItem(
            label: context.l10n.search,
            icon: Icons.search,
            onSelected: _searchChapter,
          ),
        if (_currentHtmlContent?.contains('<ruby') ?? false)
          ShioriMenuItem(
            label: 'Furigana',
            checked: !_hideReadings,
            onSelected: () => setState(() {
              _hideReadings = !_hideReadings;
              unawaited(_bookProfile.set('hideReadings', _hideReadings));
              _annotated = null;
              _updateMatch(_match);
            }),
          ),
      ],
      onWebViewPressed: (chapter.manga.value!.isLocalArchive ?? false)
          ? null
          : () async {
              final manga = chapter.manga.value!;
              final source = getSource(
                manga.lang!,
                manga.source!,
                manga.sourceId,
              )!;
              final url = await getChapterWebViewUrl(
                ref,
                source: source,
                chapter: chapter,
              );
              if (Platform.isLinux) {
                // The chosen browser, or the system default: the reader cannot
                // show a page on Linux, so the link leaves the app.
                await ExternalBrowser.open(url);
              } else {
                if (!mounted) return;
                context.push(
                  '/mangawebview',
                  extra: {
                    'url': url,
                    'sourceId': source.id.toString(),
                    'title': chapter.name!,
                  },
                );
              }
            },
    );
  }

  Widget _bottomBar(BackgroundColor backgroundColor) {
    if (!_isView && Platform.isIOS) {
      return const SizedBox.shrink();
    }
    final hasPrevChapter = _hasAdjacentChapter(false);
    final hasNextChapter = _hasAdjacentChapter(true);
    final bodyLargeColor = Theme.of(context).textTheme.bodyLarge!.color;
    final fontSize = ref.watch(novelFontSizeStateProvider);
    return Positioned(
      bottom: 0,
      child: AnimatedContainer(
        curve: Curves.ease,
        duration: const Duration(milliseconds: 300),
        width: context.width(1),
        height: (_isView ? 140 : 0),
        child: Column(
          children: [
            if (_isView)
              StreamBuilder(
                stream: _rebuildDetail.stream,
                builder: (context, asyncSnapshot) {
                  final double progressFraction =
                      _pendingSeekFraction ??
                      (maxOffset > 0
                          ? (offset / maxOffset).clamp(0.0, 1.0).toDouble()
                          : 0.0);
                  return NovelReaderProgressBar(
                    reverseHorizontal:
                        _usingBrowserReader &&
                        _readingLayout.value.isVerticalWriting,
                    progressFraction: progressFraction,
                    backgroundColor: _backgroundColor(context),
                    foregroundColor: bodyLargeColor!,
                    onPreviousChapter: hasPrevChapter
                        ? () => _goToChapter(false)
                        : null,
                    onNextChapter: hasNextChapter
                        ? () => _goToChapter(true)
                        : null,
                    onChanged: (value) {
                      if (_usingBrowserReader) {
                        setState(() {
                          _pendingSeekFraction = value;
                        });
                      } else if (_scrollController.hasClients) {
                        _scrollController.jumpTo(
                          _scrollController.position.maxScrollExtent * value,
                        );
                      }
                    },
                    onChangeEnd: (value) {
                      if (!_usingBrowserReader) return;
                      unawaited(_readerSurface.jumpToFraction(value));
                    },
                  );
                },
              ),
            if (_isView)
              Expanded(
                child: Container(
                  color: _backgroundColor(context),
                  child: Row(
                    children: [
                      Flexible(
                        child: SizedBox(
                          height: 50,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color: bodyLargeColor!,
                                    width: 0.2,
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      context.l10n.text_size,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: bodyLargeColor,
                                      ),
                                    ),
                                    IconButton(
                                      onPressed: () {
                                        final newFontSize = max(
                                          4,
                                          fontSize - 1,
                                        );
                                        ref
                                            .read(
                                              novelFontSizeStateProvider
                                                  .notifier,
                                            )
                                            .set(newFontSize);
                                      },
                                      icon: Icon(Icons.text_decrease),
                                      iconSize: 20,
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(
                                        minWidth: 40,
                                        minHeight: 40,
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5,
                                      ),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .primaryContainer
                                              .withValues(alpha: 0.5),
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                        child: Consumer(
                                          builder: (context, ref, child) {
                                            final currentFontSize = ref.watch(
                                              novelFontSizeStateProvider,
                                            );
                                            return Text(
                                              "$currentFontSize px",
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 14,
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onPrimaryContainer,
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      onPressed: () {
                                        final newFontSize = min(
                                          40,
                                          fontSize + 1,
                                        );
                                        ref
                                            .read(
                                              novelFontSizeStateProvider
                                                  .notifier,
                                            )
                                            .set(newFontSize);
                                      },
                                      icon: const Icon(Icons.text_increase),
                                      iconSize: 20,
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(
                                        minWidth: 40,
                                        minHeight: 40,
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              if (_ttsSupported)
                                IconButton(
                                  onPressed: () {
                                    setState(() {
                                      _showTts = !_showTts;
                                      if (_showTts) {
                                        _configureSpeech();
                                        _alignInitial = false;
                                        _updateMatch(null);
                                      }
                                    });
                                  },
                                  icon: Icon(
                                    _showTts
                                        ? Icons.record_voice_over
                                        : Icons.record_voice_over_outlined,
                                    color: _showTts
                                        ? Theme.of(context).colorScheme.primary
                                        : null,
                                  ),
                                  tooltip: context.l10n.tts,
                                ),

                              IconButton(
                                onPressed: () async {
                                  bool autoScrollAreadyFalse =
                                      _autoScroll.value == false;
                                  if (!autoScrollAreadyFalse) {
                                    _autoScroll.value = false;
                                  }
                                  await customDraggableTabBar(
                                    tabs: [
                                      Tab(text: context.l10n.reader),
                                      Tab(text: context.l10n.general),
                                      if (_ttsSupported)
                                        Tab(text: context.l10n.tts),
                                    ],
                                    children: [
                                      ReaderSettingsTab(
                                        readingLayout: _usingBrowserReader
                                            ? _readingLayout
                                            : null,
                                      ),
                                      GeneralSettingsTab(
                                        autoScrollPage: _autoScrollPage,
                                        autoScroll: _autoScroll,
                                        readerController: _readerController,
                                        pageOffset: _pageOffset,
                                        isEpubReader: _readingArchive,
                                      ),
                                      if (_ttsSupported) const TtsSettingsTab(),
                                    ],
                                    context: context,
                                    vsync: this,
                                  );
                                  if (!autoScrollAreadyFalse ||
                                      _autoScroll.value) {
                                    if (_autoScrollPage.value) {
                                      _autoPagescroll();
                                      _autoScroll.value = true;
                                    }
                                  }
                                },
                                icon: const Icon(Icons.settings),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _isViewFunction() {
    final fullScreenReader = ref.read(fullScreenReaderStateProvider);
    if (mounted) {
      setState(() {
        _isView = !_isView;
      });
    }
    if (fullScreenReader) {
      if (_isView) {
        restoreSystemUI();
      } else {
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersive);
      }
    }
  }

  NovelIllustrations _loadIllustrations(String html) {
    final book = epubBook;
    if (book != null) {
      return NovelIllustrations(html, (src) {
        final name = Uri.tryParse(src)?.pathSegments.lastOrNull;
        if (name == null || name.isEmpty) return null;
        final image = book.images.firstWhereOrNull(
          (entry) => entry.name == src || entry.name.split('/').last == name,
        );
        return image == null ? null : MemoryImage(image.content);
      });
    }
    final manga = chapter.manga.value;
    final source = getSource(
      manga?.lang ?? '',
      manga?.source ?? '',
      manga?.sourceId,
      installedOnly: true,
    );
    final base = source?.baseUrl ?? '';
    final chapterUrl = resolveSourceUrl(baseUrl: base, url: chapter.url ?? '');
    final headers = source == null
        ? const <String, String>{}
        : ref.read(
            headersProvider(
              source: source.name ?? '',
              lang: source.lang ?? '',
              sourceId: source.id,
            ),
          );
    return NovelIllustrations(
      html,
      (src) => novelImageProvider(
        src,
        chapter: Uri.tryParse(chapterUrl),
        source: Uri.tryParse(base),
        headers: headers,
      ),
    );
  }
}

class NovelReaderProgressBar extends StatelessWidget {
  const NovelReaderProgressBar({
    super.key,
    required this.reverseHorizontal,
    required this.progressFraction,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.onChanged,
    required this.onChangeEnd,
    this.onPreviousChapter,
    this.onNextChapter,
  });

  final bool reverseHorizontal;
  final double progressFraction;
  final Color backgroundColor;
  final Color foregroundColor;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;
  final VoidCallback? onPreviousChapter;
  final VoidCallback? onNextChapter;

  @override
  Widget build(BuildContext context) {
    final scaleX = reverseHorizontal ? -1.0 : 1.0;
    return Transform.scale(
      scaleX: scaleX,
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: CircleAvatar(
              radius: 21,
              backgroundColor: backgroundColor,
              child: IconButton(
                onPressed: onPreviousChapter,
                icon: Icon(
                  Icons.skip_previous_rounded,
                  color: onPreviousChapter == null
                      ? foregroundColor.withValues(alpha: 0.4)
                      : foregroundColor,
                ),
              ),
            ),
          ),
          Flexible(
            child: Container(
              height: 40,
              decoration: BoxDecoration(
                color: backgroundColor,
                borderRadius: BorderRadius.circular(50),
              ),
              child: Row(
                children: [
                  const SizedBox(width: 10),
                  Transform.scale(
                    scaleX: scaleX,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Text(
                        (progressFraction * 100).round().toString(),
                        style: TextStyle(
                          color: foregroundColor,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 14,
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 2,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 6,
                        ),
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 12,
                        ),
                      ),
                      child: Slider(
                        onChanged: onChanged,
                        onChangeEnd: onChangeEnd,
                        value: progressFraction,
                        min: 0,
                        max: 1,
                      ),
                    ),
                  ),
                  Transform.scale(
                    scaleX: scaleX,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Text(
                        '100',
                        style: TextStyle(
                          color: foregroundColor,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: CircleAvatar(
              radius: 21,
              backgroundColor: backgroundColor,
              child: IconButton(
                onPressed: onNextChapter,
                icon: Icon(
                  Icons.skip_next_rounded,
                  color: onNextChapter == null
                      ? foregroundColor.withValues(alpha: 0.4)
                      : foregroundColor,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
