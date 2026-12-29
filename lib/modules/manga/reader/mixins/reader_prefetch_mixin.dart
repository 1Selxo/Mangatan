import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/services/local_folders.dart';
import 'package:mangayomi/modules/manga/archive_reader/providers/archive_reader_providers.dart';
import 'package:mangayomi/modules/manga/reader/mixins/reader_memory_management.dart';
import 'package:mangayomi/modules/manga/reader/providers/reader_controller_provider.dart';
import 'package:mangayomi/modules/manga/reader/u_chap_data_preload.dart';
import 'package:mangayomi/services/reader/tall_image_slices.dart';
import 'package:mangayomi/providers/reader_state_provider.dart';
import 'package:mangayomi/modules/widgets/custom_extended_image_provider.dart';
import 'package:mangayomi/services/downloaded_chapter.dart';
import 'package:mangayomi/services/get_chapter_pages.dart';
import 'package:mangayomi/utils/extensions/others.dart';

/// Handles background chapter preloading, evicted archive page reloading,
/// ordered image prefetching, and wide-page splitting for the manga reader.
mixin ReaderPrefetchMixin<T extends ConsumerStatefulWidget>
    on ConsumerState<T>, ReaderMemoryManagement {
  bool isNextChapterPreloading = false;
  int _prefetchSessionId = 0;
  bool isLastPageTransition = false;
  final List<int> cropBorderCheckList = [];
  Timer? evictionAndPrefetchDebounce;

  DateTime? _conserveUntil;
  double? _kilobytesPerSecond;
  void reducePrefetch() {
    _conserveUntil = DateTime.now().add(const Duration(seconds: 45));
    _prefetchSessionId++;
  }

  int get pagePreloadAmount {
    final cache = PaintingBinding.instance.imageCache;
    return adaptivePreload(
      ref.read(pagePreloadAmountStateProvider),
      memoryPressure:
          (_conserveUntil?.isAfter(DateTime.now()) ?? false) ||
          cache.currentSizeBytes > cache.maximumSizeBytes * .85,
      throughput: _kilobytesPerSecond,
    );
  }

  Chapter get activeChapterForPrefetch;
  ReaderController get activeReaderControllerForPrefetch;
  int? get currentPrefetchPageViewIndex;
  bool get isReverseHorizontalForPrefetch;
  bool get isDoublePageActiveForPrefetch;
  int pageViewToActualIndexSyncForPrefetch(int pageViewIndex);

  /// Called once [count] pages were put before the one being read, so it
  /// can be kept in view.
  void onPagesInsertedBeforeCurrent(int count);

  void disposePrefetchMixin() {
    _prefetchSessionId++;
    evictionAndPrefetchDebounce?.cancel();
  }

  void addLastPageTransition(Chapter chap) {
    if (isLastPageTransition) return;
    try {
      if (!mounted || pageCount == 0) return;
      if (pages.last.isLastChapter ?? false) return;

      final added = addLastChapterTransition(chap);
      if (added && mounted) {
        setState(() {
          isLastPageTransition = true;
        });
      }
    } catch (_) {}
  }

  void preloadNextChapterData(GetChapterPagesModel chapterData, Chapter chap) {
    try {
      if (chapterData.uChapDataPreload.isEmpty || !mounted) return;

      final firstChapter = chapterData.uChapDataPreload.first.chapter;
      if (firstChapter == null) return;

      preloadNextChapter(chapterData, chap).then((success) {
        if (success && mounted) {
          setState(() {});
        }
      });
    } catch (_) {}
  }

  /// Proactively starts loading adjacent chapters at reader init.
  void proactivePreload() {
    triggerNextChapterPreload();
  }

  /// Fires off next-chapter page fetching if not already in progress.
  Future<void> triggerNextChapterPreload() async {
    if (!mounted || isNextChapterPreloading || isLastPageTransition) return;
    isNextChapterPreloading = true;
    final chapter = activeChapterForPrefetch;
    try {
      final Chapter nextChapter;
      try {
        nextChapter = activeReaderControllerForPrefetch.getNextChapter();
      } on RangeError {
        // Only reaching the end of the chapter list is terminal. A range
        // error loading the next chapter's data can be retried.
        addLastPageTransition(chapter);
        return;
      }
      if (isChapterLoaded(nextChapter)) return;
      if (isChapterEvicted(nextChapter)) {
        await checkAndReloadEvictedPages(nextChapter);
        return;
      }
      final value = await ref.read(
        getChapterPagesProvider(chapter: nextChapter).future,
      );
      if (mounted) {
        preloadNextChapterData(value, chapter);
      }
    } catch (_) {
      // A speculative preload can be retried when the reader advances.
    } finally {
      isNextChapterPreloading = false;
    }
  }

  /// Reloads a chapter's page image data if it was previously evicted by
  /// [ChapterPreloadManager.evictOldChapters].
  Future<void> checkAndReloadEvictedPages(Chapter currentChapter) async {
    if (!preloadManager.isChapterEvicted(currentChapter)) return;

    final chapterId = currentChapter.id;
    bool needsReload = false;
    for (final page in pages) {
      if (page.chapter?.id == chapterId &&
          !page.isTransitionPage &&
          page.isLocale == true &&
          page.archiveImage == null &&
          page.localImagePath == null) {
        needsReload = true;
        break;
      }
    }

    if (!needsReload) {
      // Network and image-folder pages still have their URL or file path.
      preloadManager.markChapterAsLoaded(currentChapter);
      return;
    }

    try {
      final isLocalArchive = (currentChapter.archivePath ?? '').isNotEmpty;
      final archivePath = isLocalArchive
          ? await resolveLocalArchivePath(currentChapter.archivePath!)
          : (await findDownloadedChapter(currentChapter))?.archive?.path;

      if (archivePath == null ||
          !await File(archivePath).exists() ||
          !mounted) {
        return;
      }
      final local = await ref.read(
        getArchiveDataFromFileProvider(archivePath).future,
      );
      if (!mounted) return;
      final images = local.images ?? [];
      if (preloadManager.restoreArchiveImages(currentChapter, [
        for (final image in images) image.image,
      ])) {
        setState(() {});
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error reloading evicted chapter pages: $e');
      }
    }
  }

  /// Brings the next pages' files to the disk cache, in reading order, and
  /// notes each page's file path.
  ///
  /// Nothing is decoded here: a page decodes once its widget is built, which
  /// the paged view does for the page on either side of the one read.
  Future<void> prefetchPagesInOrder() async {
    final sessionId = ++_prefetchSessionId;
    if (pages.isEmpty) return;
    final actualIdx = pageViewToActualIndexSyncForPrefetch(
      currentPrefetchPageViewIndex ?? 0,
    );
    final startIdx = actualIdx.clamp(0, pages.length - 1);

    final preloadAmount = pagePreloadAmount;
    final forwardLimit = (startIdx + preloadAmount).clamp(0, pages.length - 1);
    final backwardLimit = (startIdx - 2).clamp(0, pages.length - 1);

    final indices = [
      for (var i = startIdx; i <= forwardLimit; i++) i,
      for (var i = startIdx - 1; i >= backwardLimit; i--) i,
    ];

    final queue = List<int>.from(indices);

    Future<void> worker() async {
      while (queue.isNotEmpty) {
        if (sessionId != _prefetchSessionId || !mounted) return;
        final i = queue.removeAt(0);
        if (i >= pages.length) continue;
        final page = pages[i];
        if (page.isTransitionPage) continue;
        try {
          if (page.resolvedFilePath == null) {
            final path = await page.getLocalFilePath;
            if (sessionId != _prefetchSessionId || !mounted) return;
            if (path != null) {
              page.resolvedFilePath = path;
            }
          }

          if (page.isLocale == true) continue;
          final provider = page.getImageProvider(ref, true);
          if (provider is CustomExtendedNetworkImageProvider) {
            final clock = Stopwatch()..start();
            final bytes = await provider.getNetworkImageData();
            if (sessionId != _prefetchSessionId || !mounted) return;
            final elapsed = clock.elapsedMilliseconds;
            if (bytes != null && elapsed >= 80) {
              final sample = bytes.length * 1000 / 1024 / elapsed;
              _kilobytesPerSecond =
                  (_kilobytesPerSecond ?? sample) * .7 + sample * .3;
            }
            if (page.resolvedFilePath == null) {
              final path = await page.getLocalFilePath;
              if (sessionId != _prefetchSessionId || !mounted) return;
              if (path != null) {
                page.resolvedFilePath = path;
              }
            }
          }
        } catch (_) {}
      }
    }

    await Future.wait(
      List.generate(preloadAmount.clamp(1, 3), (_) => worker()),
    );
  }

  Future<void> handleEvictionsAndPrefetch() async {
    final chapter = activeChapterForPrefetch;
    await checkAndReloadEvictedPages(chapter);
    if (!mounted || activeChapterForPrefetch.id != chapter.id) return;

    final evictedIndices = preloadManager.evictOldChapters(chapter);
    for (final evictedIdx in evictedIndices) {
      cropBorderCheckList.remove(evictedIdx);
    }

    unawaited(prefetchPagesInOrder());
  }

  void scheduleEvictionsAndPrefetch() {
    evictionAndPrefetchDebounce?.cancel();
    evictionAndPrefetchDebounce = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      handleEvictionsAndPrefetch();
    });
  }

  void splitWidePage(int index, double width, double height) {
    if (index < 0 || index >= pages.length) return;
    final page = pages[index];
    if (page.srcRect != null || page.isTransitionPage) return;
    if (isDoublePageActiveForPrefetch) return;

    final isRTL = isReverseHorizontalForPrefetch;
    final dualPageInvert = ref.read(dualPageInvertStateProvider);
    final shouldInvert = isRTL ^ dualPageInvert;
    final halfWidth = width / 2;

    final Rect firstRect;
    final Rect secondRect;

    if (shouldInvert) {
      firstRect = Rect.fromLTWH(halfWidth, 0, halfWidth, height);
      secondRect = Rect.fromLTWH(0, 0, halfWidth, height);
    } else {
      firstRect = Rect.fromLTWH(0, 0, halfWidth, height);
      secondRect = Rect.fromLTWH(halfWidth, 0, halfWidth, height);
    }

    final page1 =
        UChapDataPreload(
            page.chapter,
            page.directory,
            page.pageUrl,
            page.isLocale,
            page.archiveImage,
            page.index,
            page.chapterUrlModel,
            page.pageIndex,
            srcRect: firstRect,
            localArtifactPath: page.localArtifactPath,
            localImagePath: page.localImagePath,
          )
          ..resolvedFilePath = page.resolvedFilePath
          ..loadedWidth = halfWidth
          ..loadedHeight = height;

    final page2 =
        UChapDataPreload(
            page.chapter,
            page.directory,
            page.pageUrl,
            page.isLocale,
            page.archiveImage,
            page.index,
            page.chapterUrlModel,
            page.pageIndex,
            srcRect: secondRect,
            localArtifactPath: page.localArtifactPath,
            localImagePath: page.localImagePath,
          )
          ..resolvedFilePath = page.resolvedFilePath
          ..loadedWidth = halfWidth
          ..loadedHeight = height;

    // The page before the one read is built, and so split, ahead of time:
    // the one read is then one further on.
    final current = currentPrefetchPageViewIndex;
    setState(() {
      preloadManager.splitPage(index, page1, page2);
    });
    if (current != null && index < current) onPagesInsertedBeforeCurrent(1);
  }

  /// Replaces a very tall page, read top to bottom, with slices of it: see
  /// [tallImageSlices].
  void splitTallPage(int index, double width, double height) {
    if (index < 0 || index >= pages.length) return;
    final page = pages[index];
    if (page.srcRect != null || page.isTransitionPage) return;
    final slices = tallImageSlices(width, height);
    if (slices.isEmpty) return;
    final parts = [
      for (final slice in slices)
        UChapDataPreload(
            page.chapter,
            page.directory,
            page.pageUrl,
            page.isLocale,
            page.archiveImage,
            page.index,
            page.chapterUrlModel,
            page.pageIndex,
            srcRect: slice,
            localArtifactPath: page.localArtifactPath,
            localImagePath: page.localImagePath,
          )
          ..resolvedFilePath = page.resolvedFilePath
          ..loadedWidth = slice.width
          ..loadedHeight = slice.height,
    ];
    setState(() => preloadManager.replacePage(index, parts));
  }
}

int adaptivePreload(
  int requested, {
  required bool memoryPressure,
  double? throughput,
}) {
  if (requested <= 0) return 0;
  if (memoryPressure || (throughput != null && throughput < 250)) return 1;
  if (throughput != null && throughput < 900) return requested.clamp(1, 3);
  return requested;
}
