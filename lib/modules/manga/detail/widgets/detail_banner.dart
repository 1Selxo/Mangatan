import 'dart:typed_data';
import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/utils/cached_network.dart';
import 'package:mangayomi/utils/constant.dart';
import 'package:mangayomi/utils/headers.dart';

/// The collapsing header banner behind the detail page's app bar: the
/// manga's cover, scrimmed to fade into the scaffold background, hidden
/// once the page has scrolled past it. A separate widget (rather than an
/// inline Consumer) so scrolling only rebuilds this, not the rest of the
/// page.
class DetailBanner extends ConsumerWidget {
  final Manga manga;
  const DetailBanner({super.key, required this.manga});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ground = Theme.of(context).scaffoldBackgroundColor;
    final width = MediaQuery.sizeOf(context).width;
    final image = manga.customCoverImage != null
        ? Image.memory(
            manga.customCoverImage as Uint8List,
            width: width,
            height: 300,
            fit: BoxFit.cover,
          )
        // The banner renders at 300 px behind an overlay;
        // decode it resized instead of at full cover
        // resolution.
        : cachedCompressedNetworkImage(
            headers: (manga.isLocalArchive ?? false)
                ? null
                : ref.watch(
                    headersProvider(
                      source: manga.source ?? '',
                      lang: manga.lang ?? '',
                      sourceId: manga.sourceId,
                    ),
                  ),
            imageUrl: toImgUrl(
              manga.customCoverFromTracker ?? manga.imageUrl ?? "",
            ),
            width: width,
            height: 300,
            fit: BoxFit.cover,
            maxBytes: 512 << 10,
          );
    return PositionedDirectional(
      start: 0,
      end: 0,
      top: 0,
      height: 300,
      child: ExcludeSemantics(
        child: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              ImageFiltered(
                imageFilter: ImageFilter.blur(
                  sigmaX: 18,
                  sigmaY: 18,
                  tileMode: TileMode.clamp,
                ),
                child: image,
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      ground.withValues(alpha: .62),
                      ground.withValues(alpha: .72),
                      ground,
                    ],
                    stops: const [0, .48, .9],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
