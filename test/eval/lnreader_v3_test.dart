import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mangayomi/eval/lnreader/service.dart';
import 'package:mangayomi/eval/model/filter.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/services/extension_store_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('v3 entries preserve the JS URL, version and existing library key', () {
    final plugin = ExtensionStoreService.lnReaderSource({
      'id': 'example',
      'name': 'Example',
      'site': 'https://example.test/',
      'lang': 'বাংলা',
      'version': '2.1.0',
      'url': 'https://example.test/.js/Example[madara].js',
      'iconUrl': 'https://example.test/icon.png',
    })!;
    expect(plugin.lang, 'bn');
    expect(plugin.id, 'lnreader-plugin-"Example"."all"'.hashCode);
    expect(plugin.versionLast, '2.1.0');
    expect(plugin.itemType, ItemType.novel);
    expect(plugin.sourceCodeLanguage, SourceCodeLanguage.lnreader);
    expect(plugin.sourceCodeUrl, 'https://example.test/.js/Example[madara].js');
  });

  test('recognizes LNReader language labels', () {
    expect(ExtensionStoreService.convertLnreaderLang('বাংলা'), 'bn');
    expect(ExtensionStoreService.convertLnreaderLang('\u200eالعربية'), 'ar');
  });

  test(
    'v3 index plugin can browse, filter, search and read chapters',
    () async {
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        return http.Response.bytes(
          utf8.encode('<div class="story"><b>雪</b><i>New</i></div>'),
          200,
          headers: {'X-WP-TotalPages': '2', 'content-type': 'text/html'},
        );
      });
      const code = r'''
const {fetchApi, fetchText} = require('@libs/fetch');
const {load} = require('cheerio');
const {Parser} = require('htmlparser2');
const {FilterTypes} = require('@libs/filterInputs');
exports.default = {
  headers: new Headers({'X-Test': 'ok'}),
  filters: {
    sort: {type: FilterTypes.Picker, label: 'Order', value: 'old',
      options: [{label:'Old',value:'old'}, {label:'New',value:'new'}]},
    tag: {type: FilterTypes.ExcludableCheckboxGroup, label: 'Tags',
      value:{include: [], exclude: ['b']},
      options:[{label:'A',value:'a'},{label:'B',value:'b'}]}
  },
  async popularNovels(page, {showLatestNovels, filters}) {
    if (page !== 1) return [];
    const data = new FormData();
    data.append('order', filters.sort.value);
    data.append('tag', filters.tag.value.exclude[0]);
    const r = await fetchApi('https://example.test/browse', {method:'POST', headers:this.headers, body:data});
    const $ = load(await r.text());
    return $('.story').map((_, el) => ({
      name: $(el).clone().children('i').remove().end().text() + (showLatestNovels ? '!' : ''),
      path: r.headers.get('X-WP-TotalPages')
    })).get();
  },
  async searchNovels(q, page) {
    await fetchText('https://example.test/search', {method:'POST',
      headers:{'Content-Type':'application/json'},body:JSON.stringify({q,page})});
    return [{name:q, path:1}];
  },
  async parseNovel(path) {
    return {name:'Novel', path, rating:'4.1', genres:['Fantasy','History'], totalPages:'2'};
  },
  async parsePage(path,page) {
    return {chapters:[{name:'Volume '+page,path:page,chapterNumber:page,page:1,releaseTime:1700000000000}]};
  },
  async parseChapter(path) {
    const res = await fetchApi('https://example.test/' + path);
    let name = '';
    const parser = new Parser({ontext(text) { name += text; }});
    parser.end(new TextDecoder().decode(await res.arrayBuffer()));
    return '<p>'+name+'</p>';
  }
};
''';
      final service = LNReaderExtensionService(
        Source(name: 'Example')..sourceCode = code,
        client: client,
      );
      addTearDown(service.dispose);
      expect(service.getHeaders()['x-test'], 'ok');
      final filters = FilterList.fromJson(service.getFilterList().toJson())
          .filters;
      (filters.first as SelectFilter).state = 1;
      final page = await service.search('', 1, filters);
      expect(page.list.single.name, '雪');
      expect(page.list.single.link, '2');
      expect(requests.last.body, 'order=new&tag=b');
      expect(requests.last.headers['x-test'], 'ok');
      expect((await service.getLatestUpdates(1)).list.single.name, '雪!');
      expect((await service.getPopular(2)).hasNextPage, isFalse);
      await service.search('a"b', 2, []);
      expect(jsonDecode(requests.last.body), {'q': 'a"b', 'page': 2});
      final novel = await service.getDetail('book');
      expect(novel.chapters!.first.name, 'Volume 2');
      expect(novel.chapters!.last.dateUpload, '1700000000000');
      expect(
        jsonDecode(await service.getHtmlContent('Novel', '1')),
        '<p>雪New</p>',
      );
    },
  );

  test(
    'binary v3 helpers preserve image data, encodings and authenticated text',
    () async {
      const code = r'''
const {gcm} = require('@libs/aes');
const {fetchText,fetchApi} = require('@libs/fetch');
exports.default = {
  async parseChapter(url) {
    const bytes = s => Uint8Array.from(s.match(/../g), n => parseInt(n, 16));
    const ciphertext = bytes('0388dace60b6a392f328c2b971b2fe78ab6e47d42cec13bdf53a67b21257bddf');
    const plaintext = gcm(new Uint8Array(16), new Uint8Array(12)).decrypt(ciphertext);
    if (plaintext.length !== 16 || plaintext.some(n => n !== 0)) throw Error('Invalid plaintext');
    ciphertext[31] ^= 1;
    let rejected = false;
    try { gcm(new Uint8Array(16), new Uint8Array(12)).decrypt(ciphertext); }
    catch (_) { rejected = true; }
    if (!rejected) throw Error('Invalid authentication tag accepted');
    const reader = new FileReader();
    reader.readAsDataURL(await (await fetchApi(url)).blob());
    return reader.result + ' ' + await fetchText(url, undefined, 'gbk');
  }
};
''';
      final service = LNReaderExtensionService(
        Source(name: 'Example')..sourceCode = code,
        client: MockClient((_) async => http.Response.bytes([0xd6, 0xd0], 200)),
      );
      addTearDown(service.dispose);
      final chapter = await service.getHtmlContent(
        'Novel',
        'https://example.test/',
      );
      expect(
        jsonDecode(chapter),
        'data:application/octet-stream;base64,1tA= 中',
      );
    },
  );

  test('a plugin error is visible instead of an empty result', () async {
    final service = LNReaderExtensionService(
      Source(name: 'Example')
        ..sourceCode = r'''
exports.default = {
  popularNovels() {throw new Error('login required');},
  parseChapter() {}
};
''',
    );
    addTearDown(service.dispose);
    await expectLater(
      service.getPopular(1),
      throwsA(predicate((e) => e.toString().contains('login required'))),
    );
  });
}
