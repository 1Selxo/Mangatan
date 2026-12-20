import 'package:material_ui/material_ui.dart';
import 'package:mangayomi/services/sync/chimahon_novel_materializer.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/modules/library/providers/library_state_provider.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/modules/library/widgets/continue_reader_button.dart';
import 'package:mangayomi/modules/manga/detail/providers/state_providers.dart';
import 'package:mangayomi/utils/platform_utils.dart';
import 'package:mangayomi/modules/library/widgets/library_entry_utils.dart';
import 'package:mangayomi/modules/widgets/bottom_text_widget.dart';
import 'package:mangayomi/modules/widgets/cover_hero.dart';
import 'package:mangayomi/modules/widgets/cover_view_widget.dart';
import 'package:mangayomi/modules/widgets/gridview_widget.dart';
import 'package:shiori/shiori.dart';

class LibraryGridViewWidget extends StatefulWidget {
  final bool isCoverOnlyGrid;
  final bool isComfortableGrid;
  final Set<int> mangaIdsList;
  final List<Manga> entriesManga;
  final bool language;
  final bool sourceBadge;
  final bool downloadedChapter;
  final bool continueReaderBtn;
  final bool localSource;
  final ItemType itemType;
  const LibraryGridViewWidget({
    super.key,
    required this.entriesManga,
    required this.isCoverOnlyGrid,
    this.isComfortableGrid = false,
    required this.language,
    this.sourceBadge = false,
    required this.downloadedChapter,
    required this.continueReaderBtn,
    required this.mangaIdsList,
    required this.localSource,
    required this.itemType,
  });

  @override
  State<LibraryGridViewWidget> createState() => _LibraryGridViewWidgetState();
}

class _LibraryGridViewWidgetState extends State<LibraryGridViewWidget> {
  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, child) {
        final gridSize = ref.watch(
          libraryGridSizeStateProvider(itemType: widget.itemType),
        );
        final missingEpubParentIds = widget.itemType == ItemType.novel
            ? missingCloudNovelParentIds()
            : const <int>{};
        return GridViewWidget(
          gridSize: gridSize,
          titleBelowCover: widget.isComfortableGrid,
          itemCount: widget.entriesManga.length,
          itemBuilder: (context, index) {
            final entry = widget.entriesManga[index];
            final isMissingEpub = isMissingCloudNovelEntry(
              entry,
              missingParentIds: missingEpubParentIds,
            );
            return Consumer(
              builder: (context, ref, child) {
                final compact =
                    !widget.isComfortableGrid && !widget.isCoverOnlyGrid;
                final resume = widget.continueReaderBtn
                    ? ContinueReaderButton(entry: entry, compact: compact)
                    : null;
                final source =
                    widget.sourceBadge && (entry.source ?? '').isNotEmpty
                    ? EntryBadgeChip(label: entry.source!)
                    : null;
                return CoverViewWidget(
                  // On TV, make the first cover the content's focus target so the
                  // d-pad reliably lands on the grid (not the app bar).
                  autofocus: isTv && index == 0,
                  heroTag: entry.id == null ? null : coverHeroTag(entry.id!),
                  isLongPressed: widget.mangaIdsList.contains(entry.id),
                  isComfortableGrid: widget.isComfortableGrid,
                  bottomTextWidget: BottomTextWidget(
                    maxLines: 2,
                    text: entry.name!,
                    isComfortableGrid: widget.isComfortableGrid,
                  ),
                  image: resolveCoverImage(entry, ref),
                  onTap: () => onTapEntry(
                    isLongPressed: ref.read(isLongPressedStateProvider),
                    ref: ref,
                    context: context,
                    entry: entry,
                  ),
                  onLongPress: () => handleLongOrSecondaryTap(
                    ref.read(isLongPressedStateProvider),
                    ref,
                    entry,
                  ),
                  onSecondaryTap: () => handleLongOrSecondaryTap(
                    ref.read(isLongPressedStateProvider),
                    ref,
                    entry,
                  ),
                  children: [
                    PositionedDirectional(
                      top: ShioriSpace.s4,
                      start: ShioriSpace.s4,
                      end: ShioriSpace.s4,
                      child: Row(
                        children: [
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                spacing: 2,
                                children: [
                                  if (isMissingEpub)
                                    const EntryBadgeChip(
                                      label: chimahonMissingEpubBadge,
                                    ),
                                  LibraryBadgeWidget(
                                    entry: entry,
                                    showLocal: widget.localSource,
                                    showDownloaded: widget.downloadedChapter,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (widget.language &&
                              (entry.lang?.isNotEmpty ?? false))
                            EntryBadgeChip(label: entry.lang!.toUpperCase()),
                        ],
                      ),
                    ),
                    if (compact)
                      BottomTextWidget(
                        text: entry.name!,
                        trailing: resume,
                        footer: source,
                      )
                    else if (resume != null || source != null)
                      PositionedDirectional(
                        bottom: 6,
                        start: 6,
                        end: 6,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Align(
                                alignment: AlignmentDirectional.bottomStart,
                                child: source,
                              ),
                            ),
                            ?resume,
                          ],
                        ),
                      ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }
}
