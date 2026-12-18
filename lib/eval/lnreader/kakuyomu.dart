import 'dart:convert';

import 'package:html/parser.dart' as html;
import 'package:mangayomi/eval/model/m_manga.dart';
import 'package:mangayomi/eval/model/m_pages.dart';

/// Kakuyomu v1.0.1 looks for the removed widget-workCard markup. The new
/// ranking response includes an ordered connection alongside unrelated
/// promoted works. Only follow references from that connection.
MPages? kakuyomuRankings(String body) {
  final state = _workState(
    html.parse(body).querySelector('script#__NEXT_DATA__')?.text,
  );
  if (state != null) {
    final root = state['ROOT_QUERY'];
    if (root is! Map) return null;
    for (final entry in root.entries) {
      if (!entry.key.toString().startsWith('rankedWorks(')) continue;
      if (entry.value case {'nodes': List nodes}) {
        final books = <MManga>[];
        for (final node in nodes) {
          if (node is! Map) continue;
          final work = state[node['__ref']];
          if (work case {
            '__typename': 'Work',
            'id': String id,
            'title': String title,
          }) {
            if (id.isEmpty || title.isEmpty) continue;
            books.add(
              MManga(
                name: title,
                link: '/works/$id',
                imageUrl: work['adminCoverImageUrl']?.toString(),
                chapters: [],
              ),
            );
          }
        }
        final info = entry.value['pageInfo'];
        return MPages(
          list: books,
          hasNextPage:
              books.isNotEmpty && info is Map && info['hasNextPage'] == true,
        );
      }
    }
  }
  return null;
}

Map? _workState(String? script) {
  if (script == null) return null;
  try {
    if (jsonDecode(script) case {
      'props': {'pageProps': {'__APOLLO_STATE__': Map state}},
    }) {
      return state;
    }
  } on FormatException {
    return null;
  }
  return null;
}

/// A work page can mention many other series. Only take the requested
/// work's cover, falling back to the site's preview card for unpublished works.
String? kakuyomuWorkCover((String, String) input) {
  final (id, body) = input;
  final document = html.parse(body);
  final state = _workState(
    document.querySelector('script#__NEXT_DATA__')?.text,
  );
  final work = state?['Work:$id'];
  if (work is! Map || work['id']?.toString() != id) return null;
  for (final candidate in [
    work['adminCoverImageUrl'],
    document.querySelector('meta[property="og:image"]')?.attributes['content'],
  ]) {
    if (candidate is! String) continue;
    final uri = Uri.tryParse(candidate.trim());
    if (uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty) {
      return uri.toString();
    }
  }
  return null;
}
