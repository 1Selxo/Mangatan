import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:mangayomi/modules/more/settings/browse/extension_server/extension_server_utils.dart';

// Hash the file that will actually be extracted. A desktop bundle exceeds
// 100 MiB, and doing this work on the UI isolate competes with reading and
// scrolling even when the updater itself runs in the background.
Future<String> _bundleDigest(String file) => Isolate.run(
  () async => 'sha256:${await sha256.bind(File(file).openRead()).first}',
);

/// A stable bundle published by the same project the manual installer uses.
class ExtensionServerRelease {
  final String version;
  final String assetName;
  final Uri url;
  final int size;
  final String digest;

  const ExtensionServerRelease({
    required this.version,
    required this.assetName,
    required this.url,
    required this.size,
    required this.digest,
  });

  static Future<ExtensionServerRelease?> latest(
    http.Client client,
    String assetName,
  ) async {
    final response = await client
        .get(
          Uri.parse(extensionServerReleaseApiUrl),
          headers: const {'Accept': 'application/vnd.github+json'},
        )
        .timeout(const Duration(seconds: 6));
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException(
        'Could not check extension server releases (${response.statusCode}).',
      );
    }
    for (final release
        in (jsonDecode(response.body) as List).cast<Map<String, dynamic>>()) {
      if (release['draft'] == true || release['prerelease'] == true) continue;
      for (final asset
          in (release['assets'] as List? ?? const [])
              .cast<Map<String, dynamic>>()) {
        if (asset['name'] != assetName) continue;
        final url = Uri.parse(asset['browser_download_url'] as String);
        final digest = asset['digest'] as String? ?? '';
        final size = asset['size'] as int? ?? 0;
        if (url.origin != 'https://github.com' ||
            url.userInfo.isNotEmpty ||
            !url.path.startsWith(
              '/1Selxo/M-Extension-Server/releases/download/',
            ) ||
            url.pathSegments.last != assetName ||
            !RegExp(r'^sha256:[a-f0-9]{64}$').hasMatch(digest) ||
            size <= 0 ||
            size > 512 * 1024 * 1024) {
          throw const FormatException(
            'Invalid extension server release metadata.',
          );
        }
        return ExtensionServerRelease(
          version: resolveExtensionServerReleaseVersion(release),
          assetName: assetName,
          url: url,
          size: size,
          digest: digest,
        );
      }
    }
    return null;
  }

  Future<void> download(
    http.Client client,
    File target, {
    void Function(int received, int total)? onProgress,
  }) async {
    final response = await client
        .send(http.Request('GET', url))
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException(
        'Could not download the extension server (${response.statusCode}).',
      );
    }
    var received = 0;
    final sink = target.openWrite();
    try {
      await sink.addStream(
        response.stream.timeout(const Duration(seconds: 30)).map((chunk) {
          received += chunk.length;
          if (received > size) {
            throw const FormatException(
              'Unexpected extension server bundle size.',
            );
          }
          onProgress?.call(received, size);
          return chunk;
        }),
      );
    } finally {
      await sink.close();
    }
    if (received != size || await _bundleDigest(target.path) != digest) {
      throw const FormatException(
        'Extension server download failed verification.',
      );
    }
  }
}
