import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/eval/mihon/bridge_protocol.dart';
import 'package:mangayomi/eval/model/source_preference.dart';
import 'package:mangayomi/main.dart' as app;
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/repositories/db_write_queue.dart';
import 'package:mangayomi/services/reconcile_mihon_sources.dart';

import '../test_utils/isar_library.dart';

void main() {
  test('a loopback refresh keeps edits and both factory results', () async {
    final temp = await Directory.systemTemp.createTemp('refresh-factory-');
    addTearDown(() => temp.delete(recursive: true));
    await Isar.initializeIsarCore(
      libraries: {Abi.current(): await isarTestLibraryPath()},
    );
    final db = app.isar = await Isar.open([
      MangaSchema,
      ChapterSchema,
      SourceSchema,
      SettingsSchema,
      SourcePreferenceSchema,
    ], directory: temp.path);
    addTearDown(() => db.close(deleteFromDisk: true));
    dbWriteQueue.reset();
    final listener = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => listener.close(force: true));
    final group = [
      for (var i = 1; i <= 6; i++)
        Source(
          id: i,
          name: 'Site $i',
          lang: 'en',
          isAdded: true,
          sourceCodeUrl: i <= 3
              ? 'https://example.test/a.apk'
              : 'https://example.test/b.apk',
          sourceCode: i <= 3 ? 'YQ==' : 'Yg==',
          itemType: ItemType.manga,
          additionalParams: encodeMihonSourceMetadata(
            sourceId: '$i',
            packageName: i <= 3 ? 'first' : 'second',
          ),
        )..sourceCodeLanguage = SourceCodeLanguage.mihon,
    ];
    await db.writeTxn(() async {
      await db.sources.putAll(group);
      await db.settings.put(
        Settings()..androidProxyServer = 'http://127.0.0.1:${listener.port}',
      );
    });
    final methods = <String>[];
    var uploads = 0;
    listener.listen((request) async {
      final response = request.response;
      response.headers.contentType = ContentType.json;
      switch (request.uri.path) {
        case '/capabilities':
          response.write(
            '{"mangatanMihonBridge":1,"sourceFactory":true,"preferenceCallbacks":true}',
          );
        case '/dalvik':
          final body = jsonDecode(await utf8.decoder.bind(request).join());
          if (body['data'] != null) uploads++;
          final firstGroup =
              body['data'] == 'YQ==' || body['extensionId'] == 'a' * 64;
          response.headers.set(
            'x-mangatan-extension-id',
            (firstGroup ? 'a' : 'b') * 64,
          );
          methods.add(body['method'] as String);
          if (methods.length == 1) {
            final first = group.first;
            await db.writeTxn(() async {
              final current = (await db.sources.get(first.id!))!;
              await db.sources.put(current..isPinned = true);
            });
          }
          response.write(
            body['method'] == 'preferencesManga'
                ? '[]'
                : jsonEncode([
                    for (final s
                        in (firstGroup ? group.take(3) : group.skip(3)))
                      {
                        'id': '${s.id}',
                        'name': s.name,
                        'lang': 'en',
                        'baseUrl': 'https://example.test',
                      },
                  ]),
          );
        default:
          response.write('mextensionserver Server Running');
      }
      await response.close();
    });
    final container = ProviderContainer(retry: (_, _) => null);
    addTearDown(container.dispose);
    final provider = FutureProvider(
      (ref) => refreshInstalledMihonFactorySources(ref),
    );
    final result = await container.read(provider.future);
    expect(result.groupsReconciled, 2);
    expect(
      result.reconciliation.sourcesByNativeId.keys,
      unorderedEquals(['1', '2', '3', '4', '5', '6']),
    );
    expect(result.unresolvedGroups, 0);
    expect(
      methods,
      unorderedEquals([
        ...List.filled(group.length, 'preferencesManga'),
        'sourcesManga',
        'sourcesManga',
      ]),
    );
    expect(uploads, 2);
    final first = (await db.sources.get(1))!;
    expect(first.isPinned, isTrue);
    expect(first.preferenceList, '[]');
    expect(first.baseUrl, 'https://example.test');
  });
}
