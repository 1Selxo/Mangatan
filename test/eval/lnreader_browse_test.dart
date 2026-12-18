import 'dart:convert';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mangayomi/eval/lnreader/service.dart';
import 'package:mangayomi/models/source.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'plugin can parse a page in an isolate with no asset messenger',
    () async {
      final library = await LNReaderExtensionService.loadHtmlLibrary();
      final name = await Isolate.run(() async {
        final service = LNReaderExtensionService(
          Source(
            name: 'Test',
            sourceCode: r"""
const {load} = require('cheerio');
exports.default = {
  async popularNovels(page) {
    const $ = load('<a href="/1">Result</a>');
    return [{name:$('a').text(), path:$('a').attr('href')}];
  }
};
""",
          ),
          htmlLibrary: library,
        );
        try {
          return (await service.getPopular(1)).list.single.name;
        } finally {
          service.dispose();
        }
      }).timeout(const Duration(seconds: 5));
      expect(name, 'Result');
    },
  );

  test('resolve relative URLs, query mutations, and ranking order', () async {
    final requests = <Uri>[];
    final client = MockClient((request) async {
      requests.add(request.url);
      return http.Response.bytes(
        utf8.encode('''
<script id="__NEXT_DATA__" type="application/json">
{"props":{"pageProps":{"__APOLLO_STATE__":{
  "Work:111":{"__typename":"Work","id":"111","title":"Promotion"},
  "Work:222":{"__typename":"Work","id":"222","title":"二"},
  "Work:333":{"__typename":"Work","id":"333","title":"一"},
  "ROOT_QUERY":{"rankedWorks({})":{"nodes":[
    {"__ref":"Work:333"},{"__ref":"Work:222"}
  ],"pageInfo":{"hasNextPage":false}}}
}}}}
</script>'''),
        200,
      );
    });
    final service = LNReaderExtensionService(
      Source(
        name: 'kakuyomu',
        baseUrl: 'https://kakuyomu.jp',
        sourceCode: r"""
const {fetchText} = require('@libs/fetch');
exports.default = {
  site:'https://kakuyomu.jp',
  async popularNovels(page) {
    const url = new URL('/rankings/all/entire', this.site);
    if (page > 1) url.searchParams.set('page', String(page));
    await fetchText(url.toString());
    return page === 1 ? [] : [{name:'Upstream result', path:'/works/123'}];
  },
  async searchNovels(q) {
    const url = new URL('../search', this.site+'/browse/latest');
    url.searchParams.set('q', q);
    await fetchText(url);
    return [];
  }
};
""",
      ),
      client: client,
    );
    addTearDown(service.dispose);
    final first = await service.getPopular(1);
    expect(first.list.map((item) => item.name), ['一', '二']);
    expect(first.list.first.link, '/works/333');
    expect(first.hasNextPage, isFalse);
    expect((await service.getPopular(2)).list.single.name, 'Upstream result');
    expect((await service.search('雪 & 雨', 1, [])).list, isEmpty);
    expect(requests.map((uri) => uri.toString()).take(2), [
      'https://kakuyomu.jp/rankings/all/entire',
      'https://kakuyomu.jp/rankings/all/entire?page=2',
    ]);
    expect(requests.last.path, '/search');
    expect(requests.last.queryParameters['q'], '雪 & 雨');
  });
}
