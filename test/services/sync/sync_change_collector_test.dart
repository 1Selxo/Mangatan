import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/services/sync/sync_change_collector.dart';
import 'package:mangayomi_sync/mangayomi_sync.dart';

void main() {
  Map<String, dynamic> manga(int clientId, String name, String link) => {
    'clientId': clientId,
    'source': 'Demo',
    'link': link,
    'itemType': 'MANGA',
    'name': name,
    'description': 'd' * 12000,
    'updatedAt': 10,
  };

  ChangedRows rows(List<Map<String, dynamic>> manga) => ChangedRows.fromRows(
    categories: const [],
    manga: manga,
    chapters: const [],
    tracks: const [],
    histories: const [],
    updates: const [],
    deleted: null,
    settings: null,
  );

  test('a row too long to send is left out, and the rest still goes', () {
    final changed = rows([
      manga(1, 'Fits', '/fits'),
      manga(2, 'Too long', 'x' * 70000),
    ]);

    expect([for (final m in changed.manga) m['clientId']], [1]);
    expect(changed.unsent.single.toString(), '"Too long" (link)');

    // What is sent passes the other end's checks: it is not refused whole.
    for (final chunk in changed.chunked(5000)) {
      expect(
        () => validateSyncRequest({'since': 0, ...chunk}),
        returnsNormally,
      );
    }
  });

  test('a long description is shortened, not a reason to leave out', () {
    final changed = rows([manga(1, 'Fits', '/fits')]);
    expect(changed.unsent, isEmpty);
    expect((changed.manga.single['description'] as String).length, 10000);
  });

  test('multi-request uploads send every parent before its children', () {
    final host = SyncEngine(MemorySyncStore());
    final upload = ChangedRows.fromRows(
      categories: const [],
      manga: [manga(1, 'One', '/one'), manga(2, 'Two', '/two')],
      chapters: [
        for (final i in [2, 1])
          {
            'clientId': 10 + i,
            'mangaClientId': i,
            'url': '/chapter',
            'updatedAt': 10,
          },
      ],
      tracks: [
        {
          'clientId': 20,
          'mangaClientId': 2,
          'itemType': 'MANGA',
          'updatedAt': 10,
        },
      ],
      histories: [
        for (final i in [1, 2])
          {
            'clientId': 30 + i,
            'mangaClientId': i,
            'chapterClientId': 10 + i,
            'itemType': 'MANGA',
            'updatedAt': 10,
          },
      ],
      updates: [
        {
          'clientId': 40,
          'mangaClientId': 2,
          'chapterName': 'Two',
          'updatedAt': 10,
        },
      ],
      settings: null,
      deleted: null,
    );

    for (final chunk in upload.chunked(1)) {
      host.handle({'since': 0, ...chunk});
    }
    final result = host.handle({'since': 0});
    expect(result['manga'], hasLength(2));
    expect(result['chapters'], hasLength(2));
    expect(result['tracks'], hasLength(1));
    expect(result['histories'], hasLength(2));
    expect(result['updates'], hasLength(1));
  });

  test('deletion-only uploads respect the server limit for every entity', () {
    final ids = List.generate(maxRowsPerEntity + 1, (i) => i + 1);
    final changes = ChangedRows.fromRows(
      categories: const [],
      manga: const [],
      chapters: const [],
      tracks: const [],
      histories: const [],
      updates: const [],
      deleted: {
        'chapters': ids,
        'manga': [42],
      },
      settings: {'data': <String, dynamic>{}, 'updatedAt': 20},
    );
    final chunks = changes.chunked(maxRowsPerEntity);
    expect(chunks, hasLength(2));
    final requests = chunks.map(validateSyncRequest).toList();
    expect(requests.expand((row) => row.deleted['chapters']!), ids);
    expect(requests.first.deleted['manga'], [42]);
    expect(requests.last.deleted['manga'], isNull);
    expect(requests.first.settings, isNotNull);
    expect(requests.last.settings, isNull);
  });
}
