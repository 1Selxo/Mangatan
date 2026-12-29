import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mangayomi/services/hoshidicts/dictionary_storage.dart';
import 'package:mangayomi/services/hoshidicts/yomitan_kanji_dictionary.dart';
import 'package:mangayomi/services/mining/dictionary_update_service.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('replacing a dictionary', () {
    const provider = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late Directory support;
    late Directory root;
    late File archive;
    late File oldData;
    late InstalledDictionary original;

    setUp(() async {
      support = await Directory.systemTemp.createTemp('dictionary-install-');
      messenger.setMockMethodCallHandler(provider, (_) async => support.path);
      root = await DictionaryStorage.instance.rootDirectory;
      final directory = await Directory(p.join(root.path, '漢字')).create();
      oldData = await File(p.join(directory.path, 'old.bin'))
          .writeAsString('old');
      await File(p.join(directory.path, 'index.json'))
          .writeAsString('{"title":"漢字","revision":"1"}');
      await DictionaryStorage.instance.renameDisplayName('漢字', 'Custom name');
      original = (await DictionaryStorage.instance.installed()).single;
      archive = await File(p.join(support.path, 'dictionary.zip'))
          .writeAsBytes(_kanjiArchive('漢字'));
    });

    tearDown(() async {
      messenger.setMockMethodCallHandler(provider, null);
      await support.delete(recursive: true);
    });

    test('reimport preserves names and removes obsolete data files', () async {
      final result = await DictionaryUpdateService().installArchive(
        archive.path,
      );
      expect(result.displayName, 'Custom name');
      expect(result.revision, '2');
      expect(result.hasKanji, isTrue);
      expect(result.hasTerms, isFalse);
      expect(await oldData.exists(), isFalse);
      expect(
        await File(p.join(oldData.parent.path, yomitanKanjiDataFileName))
            .exists(),
        isTrue,
      );
    });

    test(
      'failed manifest commit restores the complete original directory',
      () async {
        await Directory(p.join(root.path, '.mangayomi-dictionaries.json.tmp'))
            .create();
        await expectLater(
          DictionaryUpdateService().installArchive(archive.path),
          throwsA(isA<FileSystemException>()),
        );
        expect(await oldData.readAsString(), 'old');
        final restored = (await DictionaryStorage.instance.installed()).single;
        expect(restored.displayName, 'Custom name');
        expect(restored.revision, '1');
        expect(
          root.listSync().whereType<Directory>().map((d) => p.basename(d.path)),
          isNot(contains(startsWith('.dictionary-update-'))),
        );
      },
    );

    test(
      'remote updates keep the local folder when the title changes',
      () async {
        final service = DictionaryUpdateService(
          client: MockClient(
            (_) async => http.Response.bytes(_kanjiArchive('漢字 [2026]'), 200),
          ),
        );
        final result = await service.apply(
          DictionaryUpdateInfo(
            dictionary: original,
            latestDownloadUrl: 'https://example.test/dictionary.zip',
          ),
        );
        expect(result.name, '漢字');
        expect(result.displayName, 'Custom name');
        expect(result.sourceTitle, '漢字 [2026]');
        expect(result.revision, '2');
        expect(await oldData.exists(), isFalse);
      },
    );
  });

  group('hasNewerDictionaryRevision', () {
    test('compares numeric revisions component by component', () {
      expect(hasNewerDictionaryRevision('1.9', '1.10'), isTrue);
      expect(hasNewerDictionaryRevision('2.0', '1.99'), isFalse);
      expect(hasNewerDictionaryRevision('1.0', '1.0'), isFalse);
    });

    test('compares numeric revisions longer than an int', () {
      expect(
        hasNewerDictionaryRevision(
          '20240501123000000000',
          '20240601123000000000',
        ),
        isTrue,
      );
    });

    test('falls back to lexical comparison for named revisions', () {
      expect(hasNewerDictionaryRevision('2026-a', '2026-b'), isTrue);
      expect(hasNewerDictionaryRevision(null, '2'), isFalse);
    });
  });

  test('checks a compatible Yomitan remote update index', () async {
    final client = MockClient((request) async {
      expect(request.url, Uri.parse('https://example.test/index.json'));
      return http.Response(
        '{"revision":"1.10",'
        '"downloadUrl":"https://example.test/dictionary-1.10.zip"}',
        200,
      );
    });
    final service = DictionaryUpdateService(client: client);
    const dictionary = InstalledDictionary(
      name: 'Test',
      hasTerms: true,
      hasFrequencies: false,
      hasPitch: false,
      revision: '1.9',
      isUpdatable: true,
      indexUrl: 'https://example.test/index.json',
      downloadUrl: 'https://example.test/dictionary-1.9.zip',
    );

    final update = await service.check(dictionary);

    expect(update.hasUpdate, isTrue);
    expect(update.latestRevision, '1.10');
    expect(
      update.latestDownloadUrl,
      'https://example.test/dictionary-1.10.zip',
    );
  });
}

List<int> _kanjiArchive(String title) {
  final archive = Archive()
    ..addFile(
      ArchiveFile.string(
        'index.json',
        jsonEncode({'title': title, 'format': 3, 'revision': '2'}),
      ),
    )
    ..addFile(
      ArchiveFile.string(
        'kanji_bank_1.json',
        '[["小","ショウ","ちい.さい","",["small"],{}]]',
      ),
    );
  return ZipEncoder().encode(archive);
}
