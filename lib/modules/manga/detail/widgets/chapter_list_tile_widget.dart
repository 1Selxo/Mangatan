import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mangayomi/modules/widgets/custom_extended_image_provider.dart';
import 'package:mangayomi/modules/widgets/progress_center.dart';
import 'package:mangayomi/modules/novel/novel_reader_progress.dart';
import 'package:mangayomi/modules/novel/novel_reader_view.dart';
import 'package:mangayomi/utils/constant.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:marquee/marquee.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/services/epub_chapter_metadata.dart';
import 'package:mangayomi/utils/chapter_recognition.dart';
import 'package:mangayomi/utils/date.dart';
import 'package:mangayomi/utils/extensions/build_context_extensions.dart';
import 'package:mangayomi/utils/extensions/chapter_extensions.dart';
import 'package:mangayomi/utils/extensions/string_extensions.dart';
import 'package:mangayomi/utils/platform_utils.dart';
import 'package:mangayomi/modules/manga/detail/providers/state_providers.dart';
import 'package:mangayomi/modules/manga/download/download_page_widget.dart';
import 'package:mangayomi/modules/manga/download/providers/download_provider.dart';
import 'package:mangayomi/providers/reader_state_provider.dart';
import 'package:mangayomi/repositories/chapter_repository.dart';
import 'package:mangayomi/repositories/download_repository.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/photo_view_gallery.dart';

class ChapterListTileWidget extends ConsumerWidget {
  final Chapter chapter;
  final Manga manga;
  final List<Chapter> chapterList;
  final List<Chapter> allChapters;
  final bool sourceExist;
  final int displayMode;
  const ChapterListTileWidget({
    required this.chapterList,
    required this.chapter,
    required this.manga,
    required this.allChapters,
    required this.sourceExist,
    required this.displayMode,
    super.key,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = l10nLocalizations(context)!;
    final isLongPressed = ref.watch(isLongPressedStateProvider);
    final isEpubShortcut = isEpubNavigationChapter(chapter);
    ChapterSwipeAction availableAction(ChapterSwipeAction action) =>
        isEpubShortcut && action == ChapterSwipeAction.download
        ? ChapterSwipeAction.disabled
        : action;
    final swipeStartAction = availableAction(
      ref.watch(chapterSwipeStartActionStateProvider),
    );
    final swipeEndAction = availableAction(
      ref.watch(chapterSwipeEndActionStateProvider),
    );
    final dismissDirection =
        isLongPressed ||
            (swipeStartAction == ChapterSwipeAction.disabled &&
                swipeEndAction == ChapterSwipeAction.disabled)
        ? DismissDirection.none
        : swipeStartAction == ChapterSwipeAction.disabled
        ? DismissDirection.endToStart
        : swipeEndAction == ChapterSwipeAction.disabled
        ? DismissDirection.startToEnd
        : DismissDirection.horizontal;
    final epubCharacterStart = epubChapterCharacterStart(chapter);
    final displayTitle = displayMode == SortChapter.chapterNumberDisplay
        ? _chapterNumberTitle(
            chapterLabel: l10n.chapter,
            episodeLabel: l10n.episode,
          )
        : chapter.name!;
    final scheme = Theme.of(context).colorScheme;
    final read = chapter.isRead ?? false;
    final lastPage = chapter.lastPageRead ?? '';
    final progress = !read && lastPage.isNotEmpty && lastPage != '1';
    final metadata = [
      if (chapter.isFiller ?? false) 'Filler',
      if (!isEpubShortcut &&
          !(manga.isLocalArchive ?? false) &&
          (chapter.dateUpload?.isNotEmpty ?? false))
        dateFormat(chapter.dateUpload!, ref: ref, context: context),
      if (progress)
        isEpubShortcut
            ? formatNovelProgressPercentage(double.tryParse(lastPage) ?? 0)
            : manga.itemType == ItemType.anime
            ? l10n.episode_progress(
                Duration(milliseconds: int.tryParse(lastPage) ?? 0)
                    .toString()
                    .substringBefore('.'),
              )
            : l10n.page(
                manga.itemType == ItemType.manga
                    ? lastPage
                    : formatNovelProgressPercentage(
                        double.tryParse(lastPage) ?? 0,
                      ),
              ),
      if (chapter.scanlator?.isNotEmpty ?? false) chapter.scanlator!,
      if (chapter.downloadSize?.isNotEmpty ?? false) chapter.downloadSize!,
    ].where((part) => part.isNotEmpty).join(' • ');
    return Dismissible(
      key: ValueKey('chapter_swipe_${chapter.id}'),
      direction: dismissDirection,
      confirmDismiss: (direction) async {
        final action = direction == DismissDirection.startToEnd
            ? swipeStartAction
            : swipeEndAction;
        await _performSwipeAction(action, context, ref);
        return false; // Don't dismiss, snap back
      },
      background: _buildSwipeBackground(
        swipeStartAction,
        context,
        Alignment.centerLeft,
      ),
      secondaryBackground: _buildSwipeBackground(
        swipeEndAction,
        context,
        Alignment.centerRight,
      ),
      child: Material(
        color: chapterList.contains(chapter)
            ? scheme.secondaryContainer
            : Colors.transparent,
        child: GestureDetector(
          onLongPress: () => _handleInteraction(ref),
          onSecondaryTap: () => _handleInteraction(ref),
          child: ListTile(
            contentPadding: const EdgeInsetsDirectional.fromSTEB(16, 0, 8, 0),
            minVerticalPadding: 12,
            tileColor: (chapter.isFiller ?? false)
                ? scheme.primary.withValues(alpha: 0.08)
                : null,
            titleTextStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: read
                  ? scheme.onSurface.withValues(alpha: .5)
                  : scheme.onSurface,
            ),
            subtitleTextStyle: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: read
                  ? scheme.onSurface.withValues(alpha: .5)
                  : scheme.onSurfaceVariant,
            ),
            onTap: () async => _handleInteraction(ref, context),
            title: Row(
              children: [
                if (chapter.thumbnailUrl != null)
                  _thumbnailPreview(context, chapter.thumbnailUrl),
                if (!read)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: Icon(Icons.circle, size: 8, color: scheme.primary),
                  ),
                if (chapter.isBookmarked ?? false)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 2),
                    child: Icon(
                      Icons.bookmark,
                      size: 16,
                      color: scheme.primary,
                    ),
                  ),
                chapter.description != null && !isManagedEpubChapter(chapter)
                    ? Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildTitle(displayTitle, context),
                            Text(
                              chapter.description!,
                              style: Theme.of(context).textTheme.bodySmall,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      )
                    : Flexible(child: _buildTitle(displayTitle, context)),
              ],
            ),
            subtitle: metadata.isEmpty
                ? null
                : Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      metadata,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
            trailing: isEpubShortcut
                ? Text(
                    epubCharacterStart?.toString() ?? '...',
                    style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  )
                : isTv || !sourceExist || (manga.isLocalArchive ?? false)
                ? null
                : ChapterPageDownload(chapter: chapter),
          ),
        ),
      ),
    );
  }

  String _chapterNumberTitle({
    required String chapterLabel,
    required String episodeLabel,
  }) {
    final manga = chapter.manga.value;
    final label = manga?.itemType == ItemType.anime
        ? episodeLabel
        : chapterLabel;
    final capitalized = label.isEmpty
        ? label
        : '${label[0].toUpperCase()}${label.substring(1)}';
    return chapterNumberDisplayTitle(
      sourceTitle: chapter.name ?? '',
      mangaTitle: manga?.name ?? '',
      numberLabel: capitalized,
      sourceChapterNumber: chapter.chapterNumber,
    );
  }

  void _handleInteraction(WidgetRef ref, [BuildContext? context]) {
    final isLongPressed = ref.read(isLongPressedStateProvider);
    if (isLongPressed) {
      // Shift-click range selection on desktop
      if (HardwareKeyboard.instance.isShiftPressed) {
        ref
            .read(chaptersListStateProvider.notifier)
            .selectRange(chapter, allChapters);
      } else {
        ref.read(chaptersListStateProvider.notifier).update(chapter);
      }
    } else {
      if (context != null) {
        final chapterId = chapter.id;
        if (chapterId != null && isEpubNavigationChapter(chapter)) {
          final resumesSavedPosition = chapter.lastPageRead?.isNotEmpty == true;
          context.push(
            '/novelReaderView',
            extra: NovelReaderRouteArgs(
              chapterId: chapterId,
              initialEpubSpineIndex: resumesSavedPosition
                  ? null
                  : epubChapterSpineIndex(chapter),
            ),
          );
        } else {
          chapter.pushToReaderView(context, ignoreIsRead: true);
        }
      } else {
        ref.read(chaptersListStateProvider.notifier).update(chapter);
        ref.read(isLongPressedStateProvider.notifier).update(!isLongPressed);
      }
    }
  }

  Widget _buildTitle(String text, BuildContext context) =>
      _ScrollPausedTitle(text: text, title: _buildMeasuredTitle);

  Widget _buildMeasuredTitle(String text, BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // ListTile and Row already reserve the download and status icons.
        final style = DefaultTextStyle.of(context).style;
        final textPainter = TextPainter(
          text: TextSpan(text: text, style: style),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
          textDirection: Directionality.of(context),
        )..layout(maxWidth: constraints.maxWidth);
        final isOverflowing = textPainter.didExceedMaxLines;
        final height = textPainter.height;
        textPainter.dispose();

        if (isOverflowing) {
          return SizedBox(
            height: height,
            child: MediaQuery.disableAnimationsOf(context)
                ? Text(text, style: style, overflow: TextOverflow.ellipsis)
                : Marquee(
                    text: text,
                    style: style,
                    blankSpace: 40.0,
                    velocity: 30.0,
                    pauseAfterRound: const Duration(seconds: 1),
                    startPadding: 10.0,
                  ),
          );
        } else {
          return Text(text, style: style, overflow: TextOverflow.ellipsis);
        }
      },
    );
  }

  Widget _thumbnailPreview(BuildContext context, String? imageUrl) {
    final imageProvider = CustomExtendedNetworkImageProvider(
      toImgUrl(imageUrl ?? ""),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 8),
      child: GestureDetector(
        onTap: () {
          _openImage(context, imageProvider);
        },
        child: SizedBox(
          width: 50,
          height: 65,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.all(Radius.circular(5)),
              image: DecorationImage(image: imageProvider, fit: BoxFit.cover),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _performSwipeAction(
    ChapterSwipeAction action,
    BuildContext context,
    WidgetRef ref,
  ) async {
    switch (action) {
      case ChapterSwipeAction.toggleBookmark:
        final chap = chapter;
        chap.isBookmarked = !chap.isBookmarked!;
        chapterRepository.save(chap);
        break;
      case ChapterSwipeAction.toggleRead:
        final chap = chapter;
        chap.isRead = !chap.isRead!;
        if (!chap.isRead!) {
          chap.lastPageRead = "1";
        }
        chapterRepository.save(chap);
        break;
      case ChapterSwipeAction.download:
        final download = downloadRepository.getByChapterId(chapter.id);
        if (download != null && download.isDownload == true) {
          await chapter.deleteDownloadedFiles();
        } else {
          if (!isDownloadScheduled(chapter.id)) {
            await downloadRepository.enqueue(chapter);
            if (ref.context.mounted) {
              ref.invalidate(downloadChapterProvider(chapter: chapter));
              ref.read(downloadChapterProvider(chapter: chapter));
            }
          }
        }
        break;
      case ChapterSwipeAction.disabled:
        break;
    }
  }

  Widget _buildSwipeBackground(
    ChapterSwipeAction action,
    BuildContext context,
    Alignment alignment,
  ) {
    if (action == ChapterSwipeAction.disabled) {
      return const SizedBox.shrink();
    }
    Color color;
    IconData icon;
    switch (action) {
      case ChapterSwipeAction.toggleBookmark:
        color = context.primaryColor;
        icon = chapter.isBookmarked!
            ? Icons.bookmark_remove
            : Icons.bookmark_add;
        break;
      case ChapterSwipeAction.toggleRead:
        color = chapter.isRead! ? Colors.grey : Colors.green;
        icon = chapter.isRead! ? Icons.remove_done_sharp : Icons.done_all;
        break;
      case ChapterSwipeAction.download:
        final download = downloadRepository.getByChapterId(chapter.id);
        final isDownloaded = download != null && download.isDownload == true;
        color = isDownloaded ? Colors.red : context.primaryColor;
        icon = isDownloaded ? Icons.delete_outline : Icons.download;
        break;
      case ChapterSwipeAction.disabled:
        return const SizedBox.shrink();
    }

    return Container(
      color: color,
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Icon(icon, color: Colors.white),
    );
  }

  void _openImage(BuildContext context, ImageProvider imageProvider) {
    showDialog(
      context: context,
      builder: (context) {
        return Scaffold(
          backgroundColor: Colors.transparent,
          body: Stack(
            children: [
              GestureDetector(
                onTap: () => Navigator.pop(context),
                child: PhotoViewGallery.builder(
                  backgroundDecoration: const BoxDecoration(
                    color: Colors.transparent,
                  ),
                  itemCount: 1,
                  builder: (context, index) {
                    return PhotoViewGalleryPageOptions(
                      imageProvider: imageProvider,
                      minScale: PhotoViewComputedScale.contained,
                      maxScale: 2.0,
                    );
                  },
                  loadingBuilder: (context, event) {
                    return const ProgressCenter();
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// A chapter title that scrolls when it does not fit, except while the
/// list is scrolling: then it is a plain title cut off with an ellipsis.
///
/// Each overflowing title is a running marquee with its own animation and
/// pause timers, and the overflow is measured with a text layout of its
/// own. Scrolling a long series' chapter list started both for every row
/// going by, which made the scroll stutter. The titles on screen start
/// scrolling again once the list stops.
class _ScrollPausedTitle extends StatefulWidget {
  const _ScrollPausedTitle({required this.text, required this.title});

  final String text;
  final Widget Function(String text, BuildContext context) title;

  @override
  State<_ScrollPausedTitle> createState() => _ScrollPausedTitleState();
}

class _ScrollPausedTitleState extends State<_ScrollPausedTitle> {
  ValueListenable<bool>? _scrolling;
  var _isScrolling = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scrolling = Scrollable.maybeOf(context)?.position.isScrollingNotifier;
    if (identical(scrolling, _scrolling)) return;
    _scrolling?.removeListener(_onScrollingChanged);
    _scrolling = scrolling?..addListener(_onScrollingChanged);
    _isScrolling = scrolling?.value ?? false;
  }

  /// The flag can flip during layout (a list whose content changed settles
  /// its position), when a rebuild cannot be asked for: then it is applied
  /// right after the frame.
  void _onScrollingChanged() {
    void apply() {
      final value = _scrolling?.value ?? false;
      if (mounted && value != _isScrolling) {
        setState(() => _isScrolling = value);
      }
    }

    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => apply());
    } else {
      apply();
    }
  }

  @override
  void dispose() {
    _scrolling?.removeListener(_onScrollingChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _isScrolling
      ? Text(widget.text, maxLines: 1, overflow: TextOverflow.ellipsis)
      : widget.title(widget.text, context);
}
