import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mangayomi/eval/lnreader/kakuyomu.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/services/kakuyomu_cover.dart';

String _page(String id, {String? art}) {
  final data = {
    'props': {
      'pageProps': {
        '__APOLLO_STATE__': {
          'Work:2': {
            'id': '2',
            'adminCoverImageUrl': 'https://art.example/other',
          },
          'Work:$id': {'id': id, 'adminCoverImageUrl': art},
        },
      },
    },
  };
  return '''
<meta property="og:image" content="https://art.example/$id/preview">
<script id="__NEXT_DATA__" type="application/json">${jsonEncode(data)}</script>
''';
}

void main() {
  test('only LNReader links to a Kakuyomu work can request a cover', () {
    final source = Source(baseUrl: 'https://kakuyomu.jp/')
      ..sourceCodeLanguage = SourceCodeLanguage.lnreader;
    expect(kakuyomuCoverId(source, '/works/123'), '123');
    expect(kakuyomuCoverId(source, 'https://kakuyomu.jp/works/123?x=1'), '123');
    for (final link in [
      'https://elsewhere.test/works/123',
      '/works/1/episodes/9',
      '/works/abc',
      '//elsewhere.test/works/123',
      '/works/1/../../x',
      '',
    ]) {
      expect(kakuyomuCoverId(source, link), isNull);
    }
    source.baseUrl = 'https://not-kakuyomu.jp';
    expect(kakuyomuCoverId(source, '/works/123'), isNull);
    source
      ..baseUrl = 'https://kakuyomu.jp'
      ..sourceCodeLanguage = SourceCodeLanguage.mihon;
    expect(kakuyomuCoverId(source, '/works/123'), isNull);
  });

  test('prefers matching work art and falls back to the site preview', () {
    expect(
      kakuyomuWorkCover(('1', _page('1', art: 'https://art.example/book'))),
      'https://art.example/book',
    );
    expect(
      kakuyomuWorkCover(('1', _page('1'))),
      'https://art.example/1/preview',
    );
    expect(
      kakuyomuWorkCover(('1', _page('1', art: 'file:///foo'))),
      'https://art.example/1/preview',
    );
    expect(kakuyomuWorkCover(('1', _page('3'))), isNull);
    expect(kakuyomuWorkCover(('1', '<p>unavailable</p>')), isNull);
  });

  test(
    'shares queued artwork, limits concurrency and skips disposed cards',
    () async {
      final requests = <String>[];
      final threeStarted = Completer<void>();
      final allow = Completer<void>();
      final client = MockClient((request) async {
        expect(request.url.host, 'kakuyomu.jp');
        final id = request.url.pathSegments.last;
        requests.add(id);
        if (requests.length == 3) threeStarted.complete();
        await allow.future;
        return http.Response(_page(id), 200);
      });
      final container = ProviderContainer(
        overrides: [kakuyomuCoverClientProvider.overrideWithValue(client)],
      );
      addTearDown(container.dispose);
      final subs = [
        for (final id in ['10', '11', '12', '13', '14'])
          container.listen(kakuyomuCoverProvider(id), (_, _) {}),
      ];
      await threeStarted.future.timeout(const Duration(seconds: 5));
      subs.last.close();
      await container.pump();
      expect(requests, hasLength(3));
      allow.complete();
      for (final id in ['10', '11', '12', '13']) {
        expect(
          await container.read(kakuyomuCoverProvider(id).future),
          'https://art.example/$id/preview',
        );
      }
      for (final sub in subs.take(4)) {
        sub.close();
      }
      await container.pump();
      expect(
        await container.read(kakuyomuCoverProvider('10').future),
        'https://art.example/10/preview',
      );
      expect(requests, ['10', '11', '12', '13']);
    },
  );

  test('an unavailable work page does not fail the grid', () async {
    final container = ProviderContainer(
      overrides: [
        kakuyomuCoverClientProvider.overrideWithValue(
          MockClient((_) async => http.Response('', 403)),
        ),
      ],
    );
    addTearDown(container.dispose);
    expect(await container.read(kakuyomuCoverProvider('100').future), isNull);
  });
}
