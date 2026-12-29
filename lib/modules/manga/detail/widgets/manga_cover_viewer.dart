import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';
import 'package:mangayomi/eval/model/m_bridge.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/track.dart';
import 'package:mangayomi/models/track_preference.dart';
import 'package:mangayomi/modules/manga/detail/widgets/tracker_search_widget.dart';
import 'package:mangayomi/modules/widgets/progress_center.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/repositories/manga_repository.dart';
import 'package:mangayomi/repositories/track_repository.dart';
import 'package:mangayomi/utils/extensions/build_context_extensions.dart';
import 'package:mangayomi/utils/manga_cover_actions.dart';
import 'package:mangayomi/utils/constant.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/photo_view_gallery.dart';

/// Full-screen cover viewer: pinch-zoom the cover, plus - along the bottom -
/// a picker for any tracker's cover for this manga, and share/save/edit/
/// delete actions on the current one.
void showMangaCoverViewer(
  BuildContext context, {
  required Manga manga,
  required ImageProvider imageProvider,
}) {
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
            Positioned(
              bottom: 0,
              right: 0,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: ShioriSpace.s8,
                    ),
                    child: StreamBuilder(
                      stream: trackRepository.watchAllWithSyncId(),
                      builder: (context, snapshot) {
                        // The local tracker has no covers of its own.
                        final entries = [
                          for (final e in snapshot.data ?? <TrackPreference>[])
                            if (e.syncId != TrackerProviders.local.syncId) e,
                        ];
                        if (entries.isEmpty) {
                          return Container();
                        }
                        return Column(
                          children: entries
                              .map(
                                (e) => Padding(
                                  padding: const EdgeInsets.all(ShioriSpace.s8),
                                  child: MaterialButton(
                                    padding: const EdgeInsets.all(0),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(
                                        ShioriShape.card,
                                      ),
                                    ),
                                    onPressed: () async {
                                      final trackSearch =
                                          await trackersSearchDraggableMenu(
                                            context,
                                            itemType: manga.itemType,
                                            track: Track(
                                              status: TrackStatus.planToRead,
                                              syncId: e.syncId!,
                                              title: manga.name!,
                                            ),
                                          );
                                      if (trackSearch != null) {
                                        mangaRepository.save(
                                          manga
                                            ..customCoverImage = null
                                            ..customCoverFromTracker =
                                                trackSearch.coverUrl,
                                        );
                                        if (context.mounted) {
                                          Navigator.pop(context);
                                          botToast(
                                            context.l10n.cover_updated,
                                            second: 3,
                                          );
                                        }
                                      }
                                    },
                                    child: Container(
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(
                                          ShioriShape.card,
                                        ),
                                        color: trackInfos(e.syncId!).$3,
                                      ),
                                      width: 45,
                                      height: 50,
                                      child: Image.asset(
                                        trackInfos(e.syncId!).$1,
                                        height: 30,
                                      ),
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        );
                      },
                    ),
                  ),
                  SizedBox(
                    width: context.width(1),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _Bar(
                          child: IconButton(
                            tooltip: MaterialLocalizations.of(context)
                                .closeButtonTooltip,
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Symbols.close_rounded),
                          ),
                        ),
                        _Bar(
                          child: Row(
                            children: [
                              IconButton(
                                tooltip: context.l10n.share,
                                onPressed: () => exportMangaCover(
                                  context,
                                  imageProvider,
                                  manga.name,
                                  share: true,
                                ),
                                icon: const Icon(Symbols.share_rounded),
                              ),
                              IconButton(
                                tooltip: context.l10n.save,
                                onPressed: () => exportMangaCover(
                                  context,
                                  imageProvider,
                                  manga.name,
                                  share: false,
                                ),
                                icon: const Icon(Symbols.save_rounded),
                              ),
                              ShioriMenuButton(
                                icon: Symbols.edit_rounded,
                                tooltip: context.l10n.edit,
                                items: [
                                  ShioriMenuItem(
                                    label: context.l10n.edit,
                                    icon: Symbols.image_rounded,
                                    onSelected: () =>
                                        pickMangaCover(context, manga),
                                  ),
                                  if (manga.customCoverImage != null ||
                                      manga.customCoverFromTracker != null)
                                    ShioriMenuItem(
                                      label: context.l10n.delete,
                                      icon: Symbols.delete_rounded,
                                      destructive: true,
                                      onSelected: () {
                                        mangaRepository.save(
                                          manga
                                            ..customCoverImage = null
                                            ..customCoverFromTracker = null,
                                        );
                                        Navigator.pop(context);
                                      },
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// A rounded plate under the buttons over the cover, so they read on any
/// image.
class _Bar extends StatelessWidget {
  const _Bar({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(ShioriSpace.s8),
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(ShioriShape.sheet),
        color: context.shiori.color.ink1,
      ),
      child: child,
    ),
  );
}
