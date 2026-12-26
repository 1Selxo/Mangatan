import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/modules/manga/reader/subsampling_scale_image_view/src/subsampling_image_resolver.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/services/http/custom_extended_image_provider.dart';
import 'package:mangayomi/services/reader/u_chap_data_preload.dart';
import 'package:mangayomi/utils/extensions/others.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import '../../../perf/temp_path_provider.dart';

const _folder = 'cacheimagemanga';

Future<File> _cacheImage(String url, {String? folder}) async {
  final directory = await StorageProvider().createCacheDirectory(folder);
  return File('${directory.path}/${readerImageCacheFileKey(url)}').writeAsBytes(
    base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
    ),
  );
}

Future<void> _load(ImageProvider provider) async {
  final result = Completer<void>();
  final stream = provider.resolve(ImageConfiguration.empty);
  final listener = ImageStreamListener((info, _) {
    info.dispose();
    result.complete();
  }, onError: result.completeError);
  stream.addListener(listener);
  try {
    await result.future;
  } finally {
    stream.removeListener(listener);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    final previous = PathProviderPlatform.instance;
    final root = await Directory.systemTemp.createTemp('reader_retry_');
    PathProviderPlatform.instance = TempPathProvider(root.path);
    addTearDown(() async {
      imageCache.clear();
      PathProviderPlatform.instance = previous;
      await root.delete(recursive: true);
    });
  });

  test(
    'retry discards a prefetched path and resolves the image again',
    () async {
      const url = 'http://127.0.0.1:39641/image/page';
      final file = await _cacheImage(url, folder: _folder);
      final page = UChapDataPreload(null, null, null, false, null, 0, null, 0)
        ..resolvedFilePath = file.path;
      final provider = CustomExtendedNetworkImageProvider(
        url,
        imageCacheFolderName: _folder,
      );
      Future<(String?, String?, String?)> resolve({bool retry = false}) =>
          tryResolveFastPathProvider(
            provider,
            resolvedFilePath: file.path,
            preloadData: page,
            evictCache: retry,
          );
      expect((await resolve()).$1, file.path);
      expect(await file.exists(), isTrue);
      expect(await resolve(retry: true), (null, url, _folder));
      expect(page.resolvedFilePath, isNull);
      expect(await file.exists(), isFalse);
    },
  );

  test('retry keeps the original local page', () async {
    final file = await _cacheImage('local.png');
    final result = await tryResolveFastPathProvider(
      FileImage(file),
      resolvedFilePath: file.path,
      evictCache: true,
    );
    expect(result.$1, file.path);
    expect(await file.exists(), isTrue);
  });

  test('a failed thumbnail does not hide a cached reader page', () async {
    const url = 'https://example.org/page.png';
    await _cacheImage(url, folder: _folder);
    final thumbnail = CustomExtendedNetworkImageProvider(
      url,
      timeLimit: const Duration(seconds: 1),
      retries: 0,
    );
    await expectLater(_load(thumbnail), throwsStateError);
    await _load(
      CustomExtendedNetworkImageProvider(
        url,
        imageCacheFolderName: _folder,
        retries: 0,
      ),
    );
  });

  test('explicit eviction releases the thumbnail retry delay', () async {
    const url = 'https://example.org/cover.png';
    final thumbnail = CustomExtendedNetworkImageProvider(
      url,
      timeLimit: const Duration(seconds: 1),
      retries: 0,
    );
    await expectLater(_load(thumbnail), throwsStateError);
    await thumbnail.evict();
    await _cacheImage(url);
    await _load(thumbnail);
  });
}
