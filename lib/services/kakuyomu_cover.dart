import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:mangayomi/eval/lnreader/kakuyomu.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/services/http/m_client.dart';
import 'package:pool/pool.dart';

/// Ranking cards contain only the work ID. Never load arbitrary URLs supplied
/// by a plugin, or fetch the work page for cards that already have artwork.
String? kakuyomuCoverId(Source source, String? link) {
  if (source.sourceCodeLanguage != SourceCodeLanguage.lnreader ||
      Uri.tryParse(source.baseUrl ?? '')?.host != 'kakuyomu.jp' ||
      link == null) {
    return null;
  }
  final uri = Uri.tryParse(link);
  if (uri == null ||
      (uri.hasAuthority && uri.host != 'kakuyomu.jp') ||
      (uri.hasScheme && uri.scheme != 'https')) {
    return null;
  }
  return RegExp(r'^/works/(\d+)/?$').firstMatch(uri.path)?.group(1);
}

final _coverRequests = Pool(3);

final kakuyomuCoverClientProvider = Provider<http.Client>(
  (ref) => MClient.init(useDefaultUserAgent: true, showCloudFlareError: false),
);

/// Resolve only cards built by the scrolling list. A fast scroll can dispose
/// most queued cards before their turn. An active request is shared across
/// the grid and list, and a temporary failure is cached only briefly.
final kakuyomuCoverProvider = FutureProvider.autoDispose
    .family<String?, String>(
      (ref, id) => _coverRequests.withResource(() async {
        if (!ref.mounted || !RegExp(r'^\d+$').hasMatch(id)) return null;
        final keepAlive = ref.keepAlive();
        String? cover;
        try {
          final client = ref.watch(kakuyomuCoverClientProvider);
          final response = await client
              .get(Uri.https('kakuyomu.jp', '/works/$id'))
              .timeout(const Duration(seconds: 12));
          if (response.statusCode == 200) {
            cover = await compute(kakuyomuWorkCover, (id, response.body));
          }
        } on Exception {
          // A failed image lookup must not prevent opening the novel.
        } finally {
          if (ref.mounted) {
            final timer = Timer(
              cover == null
                  ? const Duration(seconds: 30)
                  : const Duration(minutes: 30),
              keepAlive.close,
            );
            ref.onDispose(timer.cancel);
          }
        }
        return cover;
      }),
    );
