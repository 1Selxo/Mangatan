import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:crypto/crypto.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:mangayomi/services/reader/u_chap_data_preload.dart';
import 'package:mangayomi/services/http/custom_extended_image_provider.dart';
import 'package:mangayomi/utils/constant.dart';
import 'package:mangayomi/utils/downloaded_page_file.dart';
import 'package:mangayomi/utils/error_toast.dart';
import 'package:mangayomi/utils/log/logger.dart';
import 'package:mangayomi/utils/headers.dart';
import 'package:mangayomi/utils/reg_exp_matcher.dart';
import 'package:path/path.dart' as p;

extension FileFormatter on num {
  String formattedFileSize({bool base1024 = true}) {
    if (this <= 0) return "0.00 B";
    final base = base1024 ? 1024 : 1000;
    final units = base1024
        ? ["B", "KiB", "MiB", "GiB", "TiB"]
        : ["B", "kB", "MB", "GB", "TB"];
    int digitGroups = (log(this) / log(base)).floor().clamp(
      0,
      units.length - 1,
    );
    return "${NumberFormat("#,##0.#").format(this / pow(base, digitGroups))} ${units[digitGroups]}";
  }
}

extension LetExtension<T> on T {
  R let<R>(R Function(T) block) {
    return block(this);
  }
}

extension MedianExtension on List<int> {
  int median() {
    final sorted = List<int>.from(this)..sort();
    var middle = sorted.length ~/ 2;
    if (sorted.length % 2 == 1) {
      return sorted[middle];
    } else {
      return ((sorted[middle - 1] + sorted[middle]) / 2).round();
    }
  }

  int arithmeticMean() {
    return isNotEmpty ? (reduce((e1, e2) => e1 + e2) / length).round() : 0;
  }
}

extension ImageProviderExtension on ImageProvider {
  Future<Uint8List?> getBytes(
    BuildContext context, {
    ImageByteFormat format = ImageByteFormat.png,
  }) async {
    final imageStream = resolve(createLocalImageConfiguration(context));
    final frame = Completer<ImageInfo?>();
    final listener = ImageStreamListener(
      (info, _) {
        if (frame.isCompleted) {
          info.dispose();
        } else {
          frame.complete(info);
        }
      },
      onError: (Object error, StackTrace? stack) {
        if (!frame.isCompleted) frame.complete(null);
      },
    );
    imageStream.addListener(listener);
    // Detach before encoding so animated covers stop sending extra frames.
    final ImageInfo? info;
    try {
      info = await frame.future.timeout(
        const Duration(seconds: 30),
        onTimeout: () => null,
      );
    } finally {
      imageStream.removeListener(listener);
    }
    if (info == null) return null;
    try {
      final bytes = await info.image.toByteData(format: format);
      return bytes == null ? null : Uint8List.sublistView(bytes);
    } finally {
      info.dispose();
    }
  }
}

extension UChapDataPreloadExtensions on UChapDataPreload {
  bool get needsArchiveImage =>
      isLocale == true &&
      localArtifactPath?.isNotEmpty == true &&
      localImagePath == null &&
      archiveImage == null;

  Future<String?> get getLocalFilePath async {
    if (isTransitionPage) return null;
    if (resolvedFilePath != null) return resolvedFilePath;
    if (localImagePath != null) {
      // Local image-folder page: this already IS a real file on disk, so
      // just hand back its path directly rather than reading it into memory
      // and writing it back out to a temp file for no reason.
      return localImagePath;
    }
    if (archiveImage != null) {
      final sourceKey = [
        chapter?.id?.toString(),
        chapter?.archivePath,
        directory?.path,
        chapter?.url,
      ].whereType<String>().where((value) => value.isNotEmpty).join('|');
      final baseName =
          'mangayomi_archive_${keyToMd5(sourceKey)}_${index ?? pageIndex}';
      final bytes = archiveImage!;
      final tempFile = await cacheImageBytesToTempFile(
        tempDir: Directory.systemTemp,
        baseName: baseName,
        extension: detectImageExtension(bytes),
        bytesProvider: () => bytes,
      );
      return tempFile.path;
    }
    if (isLocale == true && directory != null && index != null) {
      return (await findDownloadedPageFileAsync(directory!, index!))?.path;
    }
    final url = pageUrl?.url.trim();
    if (url != null && url.isNotEmpty) {
      final cachedImage = await _getCachedImageFile(url);
      if (cachedImage != null) {
        return cachedImage.path;
      }
    }
    return null;
  }

  Future<Uint8List?> get getImageBytes async {
    Uint8List? imageBytes;
    if (archiveImage != null) {
      imageBytes = archiveImage;
    } else if (localImagePath != null) {
      imageBytes = await File(localImagePath!).readAsBytes();
    } else if (isLocale == true && directory != null && index != null) {
      final file = await findDownloadedPageFileAsync(directory!, index!);
      imageBytes = await file?.readAsBytes();
    } else {
      File? cachedImage;
      // Local archives have an empty placeholder URL. Looking that up also
      // imposed a three-second network retry on every pending local page.
      final url = pageUrl?.url.trim();
      if (url != null && url.isNotEmpty) {
        cachedImage = await _getCachedImageFile(url);
        if (cachedImage == null) {
          await Future.delayed(const Duration(seconds: 3));
          cachedImage = await _getCachedImageFile(url);
        }
      }
      imageBytes = await cachedImage?.readAsBytes();
    }
    return imageBytes;
  }

  ImageProvider<Object> getImageProvider(
    WidgetRef ref,
    bool showCloudFlareError,
  ) {
    final data = this;

    if (data.isTransitionPage) {
      return const AssetImage(transparentAsset) as ImageProvider<Object>;
    }

    final isLocale = data.isLocale!;
    final archiveImage = data.archiveImage;
    return isLocale
        ? archiveImage != null
              ? MemoryImage(archiveImage)
              : data.localImagePath != null
              ? FileImage(File(data.localImagePath!))
              // Only for a page made without its file, which getChapterPages
              // no longer does: this looks the file up on every build.
              : FileImage(
                  findDownloadedPageFile(data.directory!, data.index!) ??
                      // Nothing found under any known extension - fall back
                      // to the historical .jpg guess so this still fails via
                      // FileImage's own "file not found" error handling
                      // rather than throwing here.
                      File(
                        p.join(
                          data.directory!.path,
                          "${padIndex(data.index!)}.jpg",
                        ),
                      ),
                )
        : CustomExtendedNetworkImageProvider(
            data.pageUrl!.url.trim(),
            cache: true,
            cacheMaxAge: const Duration(days: 7),
            showCloudFlareError: showCloudFlareError,
            imageCacheFolderName: "cacheimagemanga",
            headers: {
              ...data.pageUrl!.headers ?? {},
              if (ref.context.mounted)
                ...ref.watch(
                  headersProvider(
                    source: data.chapter!.manga.value!.source!,
                    lang: data.chapter!.manga.value!.lang!,
                    sourceId: data.chapter!.manga.value!.sourceId,
                  ),
                ),
            },
          ) as ImageProvider<Object>;
  }
}

/// The file name [CustomExtendedNetworkImageProvider] stores a reader page
/// under in the image cache.
///
/// The provider receives the trimmed page URL and strips the per-launch port
/// from loopback Mihon proxy URLs before hashing. A lookup that hashed the raw
/// URL instead would miss every Mihon page and stall OCR until it timed out.
@visibleForTesting
String readerImageCacheFileKey(String url) =>
    keyToMd5(CustomExtendedNetworkImageProvider.normalizeCacheUrl(url.trim()));

Future<File?> _getCachedImageFile(String url) async {
  try {
    return await CustomExtendedNetworkImageProvider.findCachedFile(
      url,
      'cacheimagemanga',
    );
  } catch (error, stack) {
    // The page is fetched through its provider instead.
    recordError(
      error,
      stack: stack,
      source: 'page_cache_lookup',
      level: LogLevel.warning,
    );
    return null;
  }
}

/// get md5 from key
String keyToMd5(String key) => md5.convert(utf8.encode(key)).toString();
