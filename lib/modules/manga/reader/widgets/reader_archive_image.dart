import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/modules/manga/reader/u_chap_data_preload.dart';
import 'package:mangayomi/modules/manga/reader/widgets/reader_page_states.dart';
import 'package:mangayomi/services/archive_reader/providers/archive_reader_providers.dart';
import 'package:mangayomi/utils/extensions/others.dart';

/// A neighboring page can be built before the reader switches chapters and
/// restores its archive. Wait for the same archive provider here, instead of
/// looking up a loose image file in a directory the archive does not have.
Widget? restoreReaderArchiveImage(
  WidgetRef ref,
  UChapDataPreload page, {
  Widget? errorPreview,
}) {
  final path = page.localArtifactPath;
  final index = page.index;
  if (path == null || index == null || !page.needsArchiveImage) return null;

  final provider = getArchiveDataFromFileProvider(path);
  final result = ref.watch(provider);
  final images = result.value?.images;
  if (images != null && index >= 0 && index < images.length) {
    final bytes = images[index].image;
    if (bytes != null) {
      page.archiveImage = bytes;
      return null;
    }
  }

  final size = MediaQuery.sizeOf(ref.context);
  return SizedBox(
    width: size.width,
    height: size.height * .8,
    child: result.isLoading
        ? const ReaderPageLoading(progress: 0)
        : errorPreview ??
              ReaderPageError(onRetry: () => ref.invalidate(provider)),
  );
}
