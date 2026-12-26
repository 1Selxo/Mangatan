import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mangayomi/eval/mihon/service.dart';
import 'package:mangayomi/eval/model/filter.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/source.dart';

void main() {
  for (final itemType in [ItemType.manga, ItemType.anime]) {
    final suffix = itemType == ItemType.anime ? 'Anime' : 'Manga';
    final listKey = itemType == ItemType.anime ? 'animes' : 'mangas';

    MihonExtensionService catalogue(MockClientHandler handler) {
      final client = MockClient(handler);
      addTearDown(client.close);
      return MihonExtensionService(
        Source(itemType: itemType, sourceCode: 'fixture'),
        'https://bridge.example',
        client: client,
        requestHeaders: const {},
      );
    }

    test(
      '$suffix search sends standalone and grouped filter choices',
      () async {
        final service = catalogue((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['method'], 'getSearch$suffix');
          expect(body['filterList'], [
            {
              'name': 'Completed',
              'type': 'CheckBoxFilter',
              'stateList': [
                {
                  'name': 'Completed',
                  'type': 'CheckBoxFilter',
                  'stateBoolean': true,
                },
              ],
            },
            {'name': 'Action', 'type': 'TriStateFilter', 'stateInt': 2},
            {
              'name': 'Options',
              'type': 'GroupFilter',
              'stateList': [
                {'name': 'Year', 'type': 'SelectFilter', 'stateInt': 1},
                {
                  'name': 'Dubbed',
                  'type': 'CheckBoxFilter',
                  'stateBoolean': false,
                },
                {'name': 'Drama', 'type': 'TriStateFilter', 'stateInt': 1},
              ],
            },
          ]);
          return http.Response(
            jsonEncode({listKey: [], 'hasNextPage': false}),
            200,
          );
        });

        await service.search('', 1, [
          CheckBoxFilter(null, 'Completed', 'completed', null, state: true),
          TriStateFilter(null, 'Action', 'action', null, state: 2),
          GroupFilter(null, 'Options', [
            SelectFilter(null, 'Year', 1, ['Any', '2026'], null),
            CheckBoxFilter(null, 'Dubbed', 'dubbed', null),
            TriStateFilter(null, 'Drama', 'drama', null, state: 1),
          ], null),
        ]);
      },
    );

    test('$suffix catalogue keeps string and list genres', () async {
      final service = catalogue((request) async {
        return http.Response(
          jsonEncode({
            listKey: [
              {'title': 'Series', 'genre': 'Action, Drama, , Mystery '},
              {
                'title': 'Legacy',
                'genres': ['Comedy', 'Fantasy'],
              },
              {'title': 'No genres', 'genre': null},
            ],
            'hasNextPage': false,
          }),
          200,
        );
      });

      final page = await service.getPopular(1);
      expect(page.list.map((series) => series.genre), [
        ['Action', 'Drama', 'Mystery'],
        ['Comedy', 'Fantasy'],
        <String>[],
      ]);
    });
  }
}
