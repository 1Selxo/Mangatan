import 'dart:convert';
import 'dart:typed_data';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart';
import 'package:http/http.dart' as http;
import 'package:mangayomi/services/webview_url.dart';

String? novelImageSource(dom.Element element) {
  for (final key in ['data-src', 'data-original', 'data-lazy-src', 'src']) {
    final value = element.attributes[key]?.trim();
    if (value != null && value.isNotEmpty) return value;
  }
  return null;
}

Map<String, String> novelImageHeaders(
  Uri uri,
  Uri? source,
  Map<String, String> headers,
) {
  final sameOrigin =
      source != null &&
      source.hasAuthority &&
      (source.scheme == 'https' || source.scheme == 'http') &&
      source.origin == uri.origin;
  return {
    for (final entry in headers.entries)
      if (sameOrigin ||
          const {
            'accept',
            'referer',
            'user-agent',
            'origin',
          }.contains(entry.key.toLowerCase()))
        entry.key: entry.value,
  };
}

/// Store illustrations inside downloaded chapters so folders remain portable.
/// Keep the original URL on failure. A broken illustration must not lose text.
Future<({String html, int missing})> offlineNovelImages(
  String raw, {
  required String base,
  required String chapter,
  required Map<String, String> headers,
  http.Client? client,
}) async {
  if (!raw.toLowerCase().contains('<img')) return (html: raw, missing: 0);
  final source = Uri.tryParse(base);
  final page = Uri.tryParse(resolveSourceUrl(baseUrl: base, url: chapter));
  String markup = raw;
  try {
    if (raw.trim().startsWith('"')) markup = jsonDecode(raw) as String;
  } on FormatException {
    return (html: raw, missing: 1);
  }
  final doc = parse(markup);
  final owner = client == null;
  final transport = client ?? http.Client();
  final saved = <String, String>{};
  int remaining = 24 * 1024 * 1024;
  int missing = 0;
  try {
    for (final image in doc.querySelectorAll('img')) {
      final src = novelImageSource(image);
      if (src == null || src.startsWith('data:')) continue;
      try {
        final uri = page?.resolve(src) ?? Uri.parse(src);
        if (!{'https', 'http'}.contains(uri.scheme) ||
            uri.userInfo.isNotEmpty ||
            uri.host.isEmpty ||
            remaining <= 0) {
          missing++;
          continue;
        }
        if (!saved.containsKey(src)) {
          var dest = uri;
          http.StreamedResponse response;
          for (var redirects = 0; ; redirects++) {
            // Recompute the permitted headers at every hop, including
            // redirects from a signed-in site to a public image host.
            final request = http.Request('GET', dest)
              ..followRedirects = false
              ..headers.addAll(novelImageHeaders(dest, source, headers));
            response = await transport
                .send(request)
                .timeout(const Duration(seconds: 12));
            final next = response.headers['location'];
            if (next == null ||
                !{301, 302, 303, 307, 308}.contains(response.statusCode)) {
              break;
            }
            await response.stream.listen(null).cancel();
            dest = dest.resolve(next);
            if (redirects >= 4 ||
                !{'https', 'http'}.contains(dest.scheme) ||
                dest.userInfo.isNotEmpty ||
                dest.host.isEmpty) {
              throw const FormatException('Invalid illustration redirect');
            }
          }
          final type =
              response.headers['content-type']
                  ?.split(';')
                  .first
                  .toLowerCase() ??
              '';
          if (response.statusCode != 200 ||
              !type.startsWith('image/') ||
              (response.contentLength ?? 0) > remaining) {
            await response.stream.listen(null).cancel();
            missing++;
            continue;
          }
          final bytes = BytesBuilder(copy: false);
          await for (final chunk in response.stream.timeout(
            const Duration(seconds: 10),
          )) {
            if (bytes.length + chunk.length > remaining) {
              throw const FormatException('Illustration too large');
            }
            bytes.add(chunk);
          }
          if (bytes.isEmpty) {
            missing++;
            continue;
          }
          remaining -= bytes.length;
          saved[src] = Uri.dataFromBytes(
            bytes.takeBytes(),
            mimeType: type,
          ).toString();
        }
        image.attributes.removeWhere(
          (key, _) => const [
            'srcset',
            'data-src',
            'data-original',
            'data-lazy-src',
          ].contains(key),
        );
        image.attributes['src'] = saved[src]!;
      } catch (_) {
        missing++;
      }
    }
    return (html: jsonEncode(doc.body?.innerHtml ?? markup), missing: missing);
  } finally {
    if (owner) transport.close();
  }
}
