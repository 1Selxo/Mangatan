import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mangayomi/eval/lnreader/http.dart';
import 'package:mangayomi/eval/lnreader/service.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/services/extension_store_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Source plugin({bool download = true}) =>
      ExtensionStoreService.lnReaderSource({
        'id': 'books',
        'name': 'Books',
        'site': 'https://books.test',
        'lang': '日本語',
        'version': '1.0.4',
        'url': 'https://catalog.test/books.js',
        'iconUrl': 'https://catalog.test/books.png',
        if (download) 'kind': 'download',
      })!;

  test('keeps the download capability for new and existing installs', () {
    final catalog = plugin();
    expect(catalog.typeSource, 'download');
    expect(catalog.isLnReaderDownload, isTrue);
    final existing = plugin(download: false);
    expect(existing.id, catalog.id);
    expect(existing.isLnReaderDownload, isFalse);
    existing.sourceCode = 'Library.prototype.getDownloadUrl=function(){}';
    expect(existing.isLnReaderDownload, isTrue);
    existing.sourceCodeLanguage = SourceCodeLanguage.javascript;
    expect(existing.isLnReaderDownload, isFalse);
  });

  test(
    'resolves a full book on demand without creating a web chapter',
    () async {
      final source = plugin()
        ..sourceCode = r'''
exports.default = {
  imageRequestInit: {headers: {Referer: 'https://books.test/'}},
  parseNovel(path) { return {path, name: '本', author: '作者'}; },
  async getDownloadUrl(path, format) {
    if (path !== '/id/本"1' || format !== 'epub') throw Error('wrong arguments');
    return '/download/id/' + format;
  }
};
''';
      final service = LNReaderExtensionService(source);
      addTearDown(service.dispose);
      const path = '/id/本"1';
      final detail = await service.getDetail(path);
      expect(detail.name, '本');
      expect(detail.chapters, isEmpty);
      final result = await service.getEpubDownload(path);
      expect(result.url.toString(), 'https://books.test/download/id/epub');
      expect(result.headers['Referer'], 'https://books.test/');
    },
  );

  test('a failed format lookup retains the original HTTP failure', () async {
    final source = plugin()
      ..sourceCode = r'''
const { fetchText } = require('@libs/fetch');
exports.default = {
  async getDownloadUrl(path) {
    await fetchText('https://books.test' + path);
    return '';
  }
};
''';
    final service = LNReaderExtensionService(
      source,
      client: MockClient((_) async => http.Response('Denied', 403)),
    );
    addTearDown(service.dispose);
    await expectLater(
      service.getEpubDownload('/id'),
      throwsA(
        isA<LNReaderHttpException>().having((e) => e.status, 'status', 403),
      ),
    );
  });

  for (final url in ['', 'file:///local', 'https://user@books.test/id']) {
    test('rejects unusable book URL "$url"', () async {
      final source = plugin()
        ..sourceCode =
            "exports.default = {getDownloadUrl() { return '$url'; }};";
      final service = LNReaderExtensionService(source);
      addTearDown(service.dispose);
      await expectLater(service.getEpubDownload('/id'), throwsFormatException);
    });
  }
}
