import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mangayomi/eval/lnreader/http.dart';
import 'package:mangayomi/eval/lnreader/service.dart';
import 'package:mangayomi/eval/lnreader/syosetu.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/services/http/m_client.dart';
import 'package:mangayomi/utils/constant.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Cheerio supplies a body for JSON chapter fragments and respects fragment mode', () async {
    final service = LNReaderExtensionService(
      Source(
        name: 'Test',
        sourceCode: r"""
const {load} = require('cheerio');
const {fetchApi} = require('@libs/fetch');
exports.default = {
  async parseChapter(url) {
    const res = await fetchApi(url);
    if (!res.ok) throw Error('Bad response');
    const {content_html} = await res.json();
    if (load(content_html, {}, false)('body').length) throw Error('Unexpected body in fragment mode');
    const page = load(content_html);
    page('script, style, iframe').remove();
    return page('body').html() || '';
  }
};
""",
      ),
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'content_html': '<p>One</p><script>unwanted()</script><p>Two</p>',
          }),
          200,
        ),
      ),
    );
    addTearDown(service.dispose);
    expect(
      jsonDecode(
        await service.getHtmlContent('Book', 'https://api.example.test/1'),
      ),
      '<p>One</p><p>Two</p>',
    );
  });

  test(
    'a first visit gets the browser user agent and keeps plugin headers',
    () async {
      final headers = <String?>[];
      final key = rhttpPoolKey(null);
      final previous = MClient.rhttpPool[key];
      MClient.rhttpPool[key] = MockClient((request) async {
        headers.add(request.headers['user-agent']);
        return http.Response('<p>Chapter</p>', 200);
      });
      addTearDown(() {
        MClient.rhttpPool.remove(key);
        if (previous != null) MClient.rhttpPool[key] = previous;
      });
      final service = LNReaderExtensionService(
        Source(
          name: 'Test',
          sourceCode: r"""
const {fetchText, fetchApi} = require('@libs/fetch');
exports.default = {
  async popularNovels() {
    await fetchApi('https://example.test/books');
    return [{name: 'Book',path:'/book'}];
  },
  async parseChapter(url) {
    return fetchText(url, {headers:{'User-Agent':'Source agent'}});
  }
};
""",
        ),
      );
      addTearDown(service.dispose);
      await service.getPopular(1);
      await service.getHtmlContent('Book', 'https://example.test/chapter');
      expect(headers, [defaultUserAgent, 'Source agent']);
    },
  );

  test(
    'failed empty lists and blank chapters preserve the verification URL',
    () async {
      var status = 403;
      final service = LNReaderExtensionService(
        Source(
          name: 'Test',
          sourceCode: r"""
const {fetchText} = require('@libs/fetch');
exports.default = {
  async popularNovels() {
    await fetchText('https://example.test/ranking');
    return [];
  },
  async parseChapter(url) {
    const text = await fetchText(url);
    return text || '<div><h2></h2></div><p><br><br></p>';
  }
};
""",
        ),
        client: MockClient(
          (request) async => http.Response(
            '',
            status,
            headers: {if (status == 403) 'cf-mitigated': 'challenge'},
          ),
        ),
      );
      addTearDown(service.dispose);
      const chapter =
          'https://api.example.test/novels/chapter/1?session=private';
      await expectLater(
        service.getPopular(1),
        throwsA(
          isA<LNReaderHttpException>()
              .having((e) => e.challenge, 'challenge', true)
              .having((e) => e.status, 'code', 403),
        ),
      );
      await expectLater(
        service.getHtmlContent('Book', chapter),
        throwsA(
          isA<LNReaderHttpException>()
              .having((e) => e.verificationUrl.toString(), 'url', chapter)
              .having(
                (e) => e.toString(),
                'display text',
                isNot(contains('private')),
              ),
        ),
      );
      status = 200;
      expect((await service.getPopular(1)).list, isEmpty);
      await expectLater(
        service.getHtmlContent('Book', chapter),
        throwsFormatException,
      );
    },
  );

  test(
    'a verification page or null result is not a readable chapter',
    () async {
      final service = LNReaderExtensionService(
        Source(
          name: 'Test',
          sourceCode: r"""
const {fetchText} = require('@libs/fetch');
exports.default = {
  async parseChapter(url) {
    if (url.endsWith('/empty')) return null;
    return fetchText(url);
  }
};
""",
        ),
        client: MockClient(
          (_) async => http.Response(
            '<main>Verifying your browser</main>',
            403,
            headers: {'cf-mitigated': 'challenge'},
          ),
        ),
      );
      addTearDown(service.dispose);
      await expectLater(
        service.getHtmlContent('Book', 'https://example.test/1'),
        throwsA(isA<LNReaderHttpException>()),
      );
      await expectLater(
        service.getHtmlContent('Book', 'https://example.test/empty'),
        throwsFormatException,
      );
    },
  );

  test(
    'plugins can recover from failed requests and return image chapters',
    () async {
      final service = LNReaderExtensionService(
        Source(
          name: 'Test',
          sourceCode: r"""
const {fetchApi} = require('@libs/fetch');
exports.default = {
  async parseChapter(url) {
    const first = await fetchApi(url);
    if (!first.ok) return '<img src="https://example.test/one.png">';
    return 'text';
  }
};
""",
        ),
        client: MockClient((_) async => http.Response('unavailable', 404)),
      );
      addTearDown(service.dispose);
      expect(
        jsonDecode(
          await service.getHtmlContent('Book', 'https://example.test/1'),
        ),
        contains('<img'),
      );
      expect(
        lnReaderChapterHasContent(
          '<p>\u200b&nbsp; \n </p><script>bad()</script>',
        ),
        isFalse,
      );
      expect(lnReaderChapterHasContent('第一章'), isTrue);
    },
  );

  test(
    'only authentication failures on a safe https address offer verification',
    () {
      for (final value in [
        'file:///tmp/data',
        'javascript:alert(1)',
        'https://user:pass@example.test',
      ]) {
        expect(
          LNReaderHttpException(Uri.parse(value), 403).verificationUrl,
          isNull,
        );
      }
      final url = Uri.parse('https://source.example/book');
      expect(LNReaderHttpException(url, 404).verificationUrl, isNull);
      expect(LNReaderHttpException(url, 401).verificationUrl, url);
      expect(
        LNReaderHttpException(url, 503, challenge: true).verificationUrl,
        url,
      );
    },
  );

  test(
    'Syosetu recovers adjacent pages without a current page marker',
    () async {
      const html = '''
<div class="c-pager"><a href="?p=1">Prev</a><a href="?p=3">Next</a></div>
<div class="p-ranklist-item__title"><a href="https://ncode.syosetu.com/n123ab/"> Title </a></div>
<div class="p-ranklist-item__title"><a href="https://other.test/n22/">Ad</a></div>
''';
      final url = Uri.parse(
        'https://yomou.syosetu.com/rank/list/type/total_total/?p=2',
      );
      final page = syosetuRankings(url, html)!;
      expect(page.list.single.name, 'Title');
      expect(page.list.single.link, '/n123ab/');
      expect(page.hasNextPage, isTrue);
      expect(
        syosetuRankings(url, html.replaceFirst('?p=3', '?p=1'))!.hasNextPage,
        isFalse,
      );
      expect(syosetuRankings(url, html.replaceFirst('?p=1', '?p=4')), isNull);
      expect(syosetuRankings(url.replace(host: 'other.test'), html), isNull);
      final service = LNReaderExtensionService(
        Source(
          name: 'Test',
          sourceCode: r"""
const {fetchText}=require('@libs/fetch');
exports.default={async popularNovels(page){
  await fetchText('https://yomou.syosetu.com/rank/list/type/total_total/?p='+page);
  return page===1 ? [{name:'Upstream',path:'/n1/'}] : [];
}};
""",
        ),
        client: MockClient((_) async => http.Response(html, 200)),
      );
      addTearDown(service.dispose);
      expect((await service.getPopular(1)).list.single.name, 'Upstream');
      expect((await service.getPopular(2)).list.single.link, '/n123ab/');
    },
  );
}
