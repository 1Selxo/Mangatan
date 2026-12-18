import 'dart:convert';

import 'package:html/parser.dart' as html;
import 'package:mangayomi/eval/model/m_manga.dart';
import 'package:mangayomi/eval/model/m_pages.dart';

/// Kakuyomu v1.0.1 looks for the removed widget-workCard markup. The new
/// ranking response includes an ordered connection alongside unrelated
/// promoted works. Only follow references from that connection.
MPages? kakuyomuRankings(String body) {
  final script = html.parse(body).querySelector('script#__NEXT_DATA__');
  if (script == null) return null;
  final Object? data;
  try {
    data = jsonDecode(script.text);
  } on FormatException {
    return null;
  }
  if (data case {'props': {'pageProps': {'__APOLLO_STATE__': Map state}}}) {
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
