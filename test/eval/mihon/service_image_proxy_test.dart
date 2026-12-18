import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mangayomi/eval/mihon/service.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/source.dart';

void main() {
  test(
    'headers unavailable at installation are retried for direct images only',
    () async {
      final methods = <String>[];
      final client = MockClient((request) async {
        final method = jsonDecode(request.body)['method'] as String;
        methods.add(method);
        return http.Response(
          jsonEncode(
            method == 'headersManga'
                ? ['Cookie', 'private']
                : [
                    {'imageUrl': 'https://reader.test/001.jpg'},
                    {'imageUrl': 'https://cdn.test/002.jpg'},
                    {
                      'imageUrl': 'https://reader.test/003.jpg',
                      'headers': {'Referer': 'page'},
                    },
                    {'imageUrl': 'http://127.0.0.1:8080/image/a'},
                  ],
          ),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final source = Source(
        itemType: ItemType.manga,
        sourceCode: 'test',
        baseUrl: 'https://reader.test',
        isAdded: true,
        headers: null,
      );
      final service = MihonExtensionService(
        source,
        'https://bridge.test',
        client: client,
        requestHeaders: const {},
      );
      final pages = await service.getPageList('/a');
      expect(methods, ['getPageList', 'headersManga']);
      expect(pages.first.headers, {'Cookie': 'private'});
      expect(pages[1].headers, isNull);
      expect(pages[2].headers, {'Referer': 'page'});
      expect(pages.last.headers, isNull);
      source.headers = '{}';
      await service.getPageList('/b');
      expect(methods.last, 'getPageList');
    },
  );

  test('resolves bridge image proxies against the configured server', () async {
    final client = MockClient(
      (request) async => http.Response(
        jsonEncode([
          {
            'index': 0,
            'url': '',
            'imageUrl': 'http://127.0.0.1:8080/image/mangakuro-token',
          },
          {'index': 1, 'url': '', 'imageUrl': 'https://cdn.example/002.jpg'},
        ]),
        200,
        headers: const {'content-type': 'application/json; charset=utf-8'},
      ),
    );
    final service = MihonExtensionService(
      Source(itemType: ItemType.manga, sourceCode: 'extension-package'),
      'http://192.168.2.112:8080',
      client: client,
      requestHeaders: const {},
    );

    final pages = await service.getPageList('/chapter/1');

    expect(pages.first.url, 'http://192.168.2.112:8080/image/mangakuro-token');
    expect(pages.last.url, 'https://cdn.example/002.jpg');
  });

  test(
    'resolves bridge poster proxies against the configured server',
    () async {
      final client = MockClient(
        (request) async => http.Response(
          jsonEncode({
            'mangas': [
              {
                'url': '/manga/1',
                'title': 'KL Raw title',
                'artist': null,
                'author': null,
                'description': null,
                'genre': null,
                'status': 0,
                'thumbnail_url': 'http://127.0.0.1:8080/image/klraw-token',
                'initialized': false,
              },
            ],
            'hasNextPage': false,
          }),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        ),
      );
      final service = MihonExtensionService(
        Source(itemType: ItemType.manga, sourceCode: 'extension-package'),
        'https://bridge.example',
        client: client,
        requestHeaders: const {},
      );

      final pages = await service.getPopular(1);

      expect(
        pages.list.single.imageUrl,
        'https://bridge.example/image/klraw-token',
      );
    },
  );
}
