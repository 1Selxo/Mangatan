import 'package:html/parser.dart' as html;
import 'package:mangayomi/eval/model/m_manga.dart';
import 'package:mangayomi/eval/model/m_pages.dart';

/// The v1.1.5 plugin assumes a missing .is-current marker means page one.
/// The ranking site now links to adjacent pages without a current marker.
MPages? syosetuRankings(Uri request, String body) {
  if (request.host != 'yomou.syosetu.com' ||
      !request.path.startsWith('/rank/')) {
    return null;
  }
  final page = int.tryParse(request.queryParameters['p'] ?? '1');
  if (page == null || page < 1) return null;
  final document = html.parse(body);
  final adjacent = <String?>{
    for (final link in document.querySelectorAll('.c-pager a[href]'))
      Uri.tryParse(link.attributes['href']!)?.queryParameters['p'],
  };
  // A redirect to the first page must not append the same novels forever.
  if (page > 1 && !adjacent.contains('${page - 1}')) return null;

  final items = <MManga>[];
  for (final link in document.querySelectorAll(
    '.p-ranklist-item__title a[href]',
  )) {
    final uri = Uri.tryParse(link.attributes['href']!);
    final title = link.text.trim();
    if (uri == null ||
        uri.host != 'ncode.syosetu.com' ||
        !RegExp(r'^/n[0-9a-z]+/$').hasMatch(uri.path) ||
        title.isEmpty) {
      continue;
    }
    items.add(MManga(name: title, link: uri.path, chapters: []));
  }
  if (items.isEmpty) return null;
  return MPages(list: items, hasNextPage: adjacent.contains('${page + 1}'));
}
