import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_qjs/flutter_qjs.dart';
import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;
import 'package:mangayomi/eval/lnreader/http.dart';
import 'package:mangayomi/eval/lnreader/m_plugin.dart';
import 'package:mangayomi/eval/model/filter.dart';
import 'package:mangayomi/eval/model/m_chapter.dart';
import 'package:mangayomi/eval/model/m_manga.dart';
import 'package:mangayomi/eval/model/m_pages.dart';
import 'package:mangayomi/eval/model/source_preference.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/page.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/models/video.dart';
import 'package:mangayomi/repositories/source_preference_repository.dart';

import '../interface.dart';
import 'filters.dart';
import 'js_libs.dart';
import 'js_polyfills.dart';
import 'kakuyomu.dart';
import 'syosetu.dart';

// QuickJS returns owned references even for expressions that only install
// a bridge function. Release them before tearing down the native runtime.
class _LnRuntime extends QuickJsRuntime2 {
  _LnRuntime() : super(stackSize: 4 * 1024 * 1024);
  final _references = <JSRef>[];

  @override
  JsEvalResult evaluate(
    String code, {
    String? name,
    int? evalFlags,
    String? sourceUrl,
  }) {
    final result = super.evaluate(
      code,
      name: name,
      evalFlags: evalFlags,
      sourceUrl: sourceUrl,
    );
    if (result.rawResult case final JSRef ref) _references.add(ref);
    return result;
  }

  @override
  void dispose() {
    JavascriptRuntime.channelFunctionsRegistered.remove(getEngineInstanceId());
    for (final ref in _references) {
      ref.free();
    }
    _references.clear();
    super.dispose();
  }
}

JavascriptRuntime getJavascriptRuntime() =>
    _LnRuntime()..enableHandlePromises();

typedef LNReaderEpubDownload = ({Uri url, Map<String, String> headers});

class LNReaderExtensionService implements ExtensionService {
  late JavascriptRuntime runtime;
  @override
  late Source source;
  bool _isInitialized = false;
  final http.Client? client;
  final String? htmlLibrary;
  Future<void>? _htmlReady;
  late JsHttpClient _http;
  (Uri, String)? _rankingPage;

  LNReaderExtensionService(this.source, {this.client, this.htmlLibrary});

  // Resolve the asset on the root isolate. Desktop engines can leave the
  // flutter/assets response pending indefinitely on a background messenger.
  static Future<String> loadHtmlLibrary() =>
      rootBundle.loadString('assets/lnreader_html.js');

  // Synchronous metadata reads do not need the HTML parser. Only load it
  // once per runtime, before the first asynchronous plugin call.
  Future<void> _prepareHtml() async {
    final result = runtime.evaluate(htmlLibrary ?? await loadHtmlLibrary());
    if (result.isError) throw FormatException(result.stringResult);
  }

  void _init() {
    if (_isInitialized) return;
    runtime = getJavascriptRuntime();
    runtime.evaluate(
      'const module = {exports: {}}; const exports = module.exports;',
    );
    JsPolyfills(runtime).init();
    _http = JsHttpClient(
      runtime,
      client: client,
      onPage: (uri, body) {
        if ((uri.host == 'kakuyomu.jp' && uri.path.startsWith('/rankings/')) ||
            (uri.host == 'yomou.syosetu.com' &&
                uri.path.startsWith('/rank/'))) {
          _rankingPage = (uri, body);
        }
      },
    )..init();
    JsLibs(runtime).init();
    runtime.onMessage('ln_storage_get', (dynamic args) {
      final key = args[0]?.toString();
      if (key == null) return null;
      return _getStoredPreference(key);
    });
    runtime.onMessage('ln_storage_set', (dynamic args) {
      final key = args[0]?.toString();
      if (key == null) return null;
      _setStoredPreference(key, args[1]);
      return null;
    });
    runtime.onMessage('ln_storage_delete', (dynamic args) {
      final key = args[0]?.toString();
      if (key == null) return null;
      _deleteStoredPreference(key);
      return null;
    });
    runtime.evaluate('''
const require = (package) => {
  switch (package) {
    case "htmlparser2":
        return {Parser: function(...args) { return new lnHtml.Parser(...args); }};
    case "cheerio":
        return {load: (...args) => lnHtml.load(...args)};
    case "dayjs":
        return module.exports.dayjs;
    case "urlencode":
        return {encode: urlencode, decode: urldecode};
    case "@libs/pluginError":
        // The v3 bundles supply their own fallback for this optional module.
        return undefined;
    case "@libs/aes":
        return {gcm};
    case "@libs/fetch":
        return {fetchApi: fetchApi, fetchText: fetchText};
    case "@libs/novelStatus":
        return {NovelStatus: NovelStatus};
    case "@libs/isAbsoluteUrl":
        return {isUrlAbsolute: isUrlAbsolute};
    case "@libs/filterInputs":
        return {
          FilterTypes: FilterTypes,
          isPickerValue: isPickerValue,
          isCheckboxValue: isCheckboxValue,
          isSwitchValue: isSwitchValue,
          isTextValue: isTextValue,
          isXCheckboxValue: isXCheckboxValue
        };
    case "@libs/defaultCover":
        return {defaultCover: 'https://raw.githubusercontent.com/LNReader/lnreader-plugins/refs/heads/master/public/static/coverNotAvailable.webp'};
    case "@libs/storage":
        if (!globalThis._lnStorage) globalThis._lnStorage = {};
        const pId = ${jsonEncode((source.id ?? source.name ?? 'default').toString())};
        const getStoreKey = (k) => pId + "_DB_" + k;
        return {
          storage: {
            get: (key, raw) => {
              const fullKey = getStoreKey(key);
              const item = globalThis._lnStorage[fullKey];
              if (item !== undefined) {
                if (item.expires && Date.now() > item.expires) {
                  delete globalThis._lnStorage[fullKey];
                  return undefined;
                }
                return raw ? item : item.value;
              }
              try {
                const fromDart = sendMessage("ln_storage_get", JSON.stringify([key]));
                if (fromDart !== undefined && fromDart !== null) {
                  return raw ? { created: new Date(), value: fromDart } : fromDart;
                }
              } catch (_) {}
              if (typeof extension !== "undefined" && extension && extension.pluginSettings && extension.pluginSettings[key]) {
                const defVal = extension.pluginSettings[key].value;
                if (defVal !== undefined) {
                  return raw ? { created: new Date(), value: defVal } : defVal;
                }
              }
              return undefined;
            },
            set: (key, value, expires) => {
              const fullKey = getStoreKey(key);
              let exp = expires;
              if (exp instanceof Date) exp = exp.getTime();
              globalThis._lnStorage[fullKey] = {
                created: new Date(),
                value: value,
                expires: exp
              };
              try {
                sendMessage("ln_storage_set", JSON.stringify([key, value]));
              } catch (_) {}
            },
            delete: (key) => {
              delete globalThis._lnStorage[getStoreKey(key)];
              try {
                sendMessage("ln_storage_delete", JSON.stringify([key]));
              } catch (_) {}
            },
            clearAll: () => {
              const prefix = pId + "_DB_";
              Object.keys(globalThis._lnStorage).forEach(k => {
                if (k.startsWith(prefix)) delete globalThis._lnStorage[k];
              });
            },
            getAllKeys: () => {
              const prefix = pId + "_DB_";
              return Object.keys(globalThis._lnStorage)
                .filter(k => k.startsWith(prefix))
                .map(k => k.replace(prefix, ''));
            }
          },
          localStorage: {
            get: () => {
              const data = globalThis._lnStorage[pId + "_LocalStorage"];
              return data !== undefined ? data : undefined;
            }
          },
          sessionStorage: {
            get: () => {
              const data = globalThis._lnStorage[pId + "_SessionStorage"];
              return data !== undefined ? data : undefined;
            }
          }
        };
    default:
        return {};
  }
};
''');
    final result = runtime.evaluate('''
(function(module, exports, require) {
${source.sourceCode}
})(module, exports, require);
const extension = module.exports.default ?? module.exports;
if (!extension || typeof extension !== "object" || !Object.keys(extension).length) {
  throw new Error("Invalid LNReader plugin");
}
''');
    _isInitialized = true;
    if (result.isError) {
      dispose();
      throw FormatException('${source.name}: ${result.stringResult}');
    }
  }

  @override
  void dispose() {
    if (!_isInitialized) return;
    _htmlReady = null;
    runtime.dispose();
    _isInitialized = false;
  }

  @override
  Map<String, String> getHeaders() {
    _init();
    try {
      final res = runtime.evaluate(
        'JSON.stringify((extension.imageRequestInit && extension.imageRequestInit.headers) ? extension.imageRequestInit.headers : (extension.headers || null))',
      );
      final decoded = jsonDecode(res.stringResult) as Map?;
      if (decoded != null) {
        return decoded.map((k, v) => MapEntry(k.toString(), v.toString()));
      }
    } catch (_) {}
    return {};
  }

  @override
  bool get supportsLatest {
    return true;
  }

  @override
  String get sourceBaseUrl {
    return source.baseUrl!;
  }

  Future<MPages> _list(String call) async {
    _rankingPage = null;
    final raw = await _extensionCallAsync<List>(call);
    if (raw.isEmpty && _http.lastFailure != null) throw _http.lastFailure!;
    final rankingPage = _rankingPage;
    _rankingPage = null;
    if (raw.isEmpty && rankingPage != null) {
      final (uri, body) = rankingPage;
      final fallback = uri.host == 'kakuyomu.jp'
          ? kakuyomuRankings(body)
          : syosetuRankings(uri, body);
      if (fallback != null) return fallback;
    }
    final items = raw.map((e) {
      final novel = NovelItem.fromJson(e);
      return MManga(
        name: novel.name,
        imageUrl: novel.cover,
        link: novel.path,
        chapters: [],
      );
    }).toList();
    return MPages(list: items, hasNextPage: items.isNotEmpty);
  }

  @override
  Future<MPages> getPopular(int page) => _list(
    'popularNovels($page, {showLatestNovels: false, filters: extension.filters})',
  );

  @override
  Future<MPages> getLatestUpdates(int page) => _list(
    'popularNovels($page, {showLatestNovels: true, filters: extension.filters})',
  );

  @override
  Future<MPages> search(String query, int page, List<dynamic> filters) {
    // LNReader applies filters to popularNovels. Text search is a separate
    // two-argument API with no filter input.
    if (query.isEmpty) {
      final values = jsonEncode(lnReaderFilterValues(filters));
      return _list(
        'popularNovels($page, {showLatestNovels: false, filters: lnFilters($values)})',
      );
    }
    return _list('searchNovels(${jsonEncode(query)}, $page)');
  }

  @override
  Future<MManga> getDetail(String url) async {
    List<ChapterItem>? chapters = [];
    final item = SourceNovel.fromJson(
      await _extensionCallAsync('parseNovel(${jsonEncode(url)})'),
    );
    if (_http.lastFailure != null &&
        (item.name.trim().isEmpty || (item.chapters?.isEmpty ?? true))) {
      throw _http.lastFailure!;
    }
    chapters = item.chapters ?? [];
    if ((chapters.isEmpty || (item.totalPages ?? 1) > 1) &&
        runtime.evaluate('typeof extension.parsePage').stringResult ==
            'function') {
      final paginatedChapters = <ChapterItem>[...chapters];
      int pageNum = paginatedChapters.isEmpty ? 1 : 2;
      final maxPages = item.totalPages ?? 50;
      while (pageNum <= maxPages) {
        try {
          final raw = await _extensionCallAsync<Map<String, dynamic>>(
            'parsePage(${jsonEncode(item.path)}, ${jsonEncode(pageNum.toString())})',
          );
          final sourcePage = SourcePage.fromJson(raw);
          if (sourcePage.chapters.isEmpty) break;
          paginatedChapters.addAll(sourcePage.chapters);
          if (item.totalPages == null &&
              (sourcePage.chapters.length < 5 || pageNum >= 50)) {
            break;
          }
          pageNum++;
        } catch (_) {
          if (paginatedChapters.isEmpty) rethrow;
          break;
        }
      }
      if (paginatedChapters.isNotEmpty) {
        chapters = paginatedChapters;
      }
    }

    final chaps = chapters
        .map(
          (e) => MChapter(
            name: e.name,
            url: e.path,
            scanlator: e.scanlator,
            dateUpload: e.releaseTime != null
                ? DateTime.tryParse(e.releaseTime!)?.millisecondsSinceEpoch
                          .toString() ??
                      int.tryParse(e.releaseTime!)?.toString() ??
                      DateTime.now().millisecondsSinceEpoch.toString()
                : DateTime.now().millisecondsSinceEpoch.toString(),
          ),
        )
        .toList();
    return MManga(
      name: item.name,
      imageUrl: item.cover,
      link: item.path,
      artist: item.artist,
      author: item.author,
      description: item.summary,
      status: switch (item.status) {
        "Ongoing" => Status.ongoing,
        "Completed" || "Publishing Finished" => Status.completed,
        "On Hiatus" => Status.onHiatus,
        "Cancelled" => Status.canceled,
        _ => Status.unknown,
      },
      genre: item.genres?.split(","),
      chapters: chaps.reversed.toList(),
    );
  }

  Future<LNReaderEpubDownload> getEpubDownload(String path) async {
    _init();
    if (runtime.evaluate('typeof extension.getDownloadUrl').stringResult !=
        'function') {
      throw UnsupportedError('${source.name} does not support EPUB downloads.');
    }
    final value = await _extensionCallAsync<String?>(
      'getDownloadUrl(${jsonEncode(path)}, "epub")',
    );
    if (value == null || value.trim().isEmpty) {
      throw _http.lastFailure ??
          FormatException('${source.name} has no EPUB for this book.');
    }
    final url = Uri.parse(sourceBaseUrl).resolve(value.trim());
    if (!{'https', 'http'}.contains(url.scheme) ||
        url.host.isEmpty ||
        url.userInfo.isNotEmpty) {
      throw FormatException('${source.name} returned an invalid EPUB URL.');
    }
    return (url: url, headers: getHeaders());
  }

  @override
  Future<List<PageUrl>> getPageList(String url) async {
    return [];
  }

  @override
  Future<List<Video>> getVideoList(String url) async {
    return [];
  }

  @override
  Future<String> getHtmlContent(String name, String url) async {
    // Both the reader and the offline downloader expect a JSON string.
    final chapter = await _extensionCallAsync<String?>(
      'parseChapter(${jsonEncode(url)})',
    );
    if (_http.lastFailure?.challenge == true ||
        chapter == null ||
        !lnReaderChapterHasContent(chapter)) {
      throw _http.lastFailure ??
          FormatException(
            '${source.name} returned an empty chapter. Please retry.',
          );
    }
    return jsonEncode(chapter);
  }

  @override
  Future<String> cleanHtmlContent(String html) async {
    return html;
  }

  @override
  FilterList getFilterList() {
    _init();
    final result = runtime.evaluate('JSON.stringify(extension.filters || {})');
    final definitions = jsonDecode(result.stringResult);
    if (definitions is List) {
      return FilterList(fromJsonFilterValuesToList(definitions));
    }
    return lnReaderFilters(definitions);
  }

  @override
  List<SourcePreference> getSourcePreferences() {
    _init();
    try {
      final res = runtime.evaluate('JSON.stringify(extension.pluginSettings)');
      final decoded = jsonDecode(res.stringResult);
      if (decoded == null) return [];

      final list = <SourcePreference>[];

      if (decoded is Map<String, dynamic>) {
        decoded.forEach((key, val) {
          if (val is! Map<String, dynamic>) return;
          final pref = _mapPluginSettingToSourcePreference(key, val);
          if (pref != null) {
            list.add(pref);
          }
        });
      } else if (decoded is List) {
        for (final item in decoded) {
          if (item is Map<String, dynamic>) {
            final key = item['key']?.toString();
            if (key != null &&
                (item['switchPreferenceCompat'] != null ||
                    item['checkBoxPreference'] != null ||
                    item['listPreference'] != null ||
                    item['multiSelectListPreference'] != null ||
                    item['editTextPreference'] != null)) {
              list.add(SourcePreference.fromJson(item)..sourceId = source.id);
            } else if (key != null) {
              final pref = _mapPluginSettingToSourcePreference(key, item);
              if (pref != null) list.add(pref);
            }
          }
        }
      }

      return list;
    } catch (_) {
      return [];
    }
  }

  SourcePreference? _mapPluginSettingToSourcePreference(
    String key,
    Map<String, dynamic> setting,
  ) {
    final label = setting['label']?.toString() ?? key;
    final type = setting['type']?.toString();
    final defaultValue = setting['value'];

    SourcePreference? savedPref;
    if (source.id != null) {
      try {
        savedPref = sourcePreferenceRepository.findByKey(source.id, key);
      } catch (_) {}
    }

    // Switch
    if (type == 'Switch' || (type == null && defaultValue is bool)) {
      final currentVal =
          savedPref?.switchPreferenceCompat?.value ??
          savedPref?.checkBoxPreference?.value ??
          (defaultValue is bool ? defaultValue : false);
      return SourcePreference(
        key: key,
        sourceId: source.id,
        switchPreferenceCompat: SwitchPreferenceCompat(
          title: label,
          summary: '',
          value: currentVal,
        ),
      );
    }

    // Select
    if (type == 'Select') {
      final rawOptions = setting['options'];
      final options = rawOptions is List ? rawOptions : [];
      final entries = <String>[];
      final entryValues = <String>[];
      for (final opt in options) {
        if (opt is Map) {
          entries.add(opt['label']?.toString() ?? '');
          entryValues.add(opt['value']?.toString() ?? '');
        }
      }
      final curVal =
          savedPref?.listPreference?.entryValues != null &&
              savedPref!.listPreference!.valueIndex != null &&
              savedPref.listPreference!.valueIndex! >= 0 &&
              savedPref.listPreference!.valueIndex! <
                  savedPref.listPreference!.entryValues!.length
          ? savedPref.listPreference!.entryValues![savedPref
                .listPreference!
                .valueIndex!]
          : (defaultValue?.toString() ?? '');
      final idx = entryValues.indexOf(curVal);
      return SourcePreference(
        key: key,
        sourceId: source.id,
        listPreference: ListPreference(
          title: label,
          summary: '',
          entries: entries,
          entryValues: entryValues,
          valueIndex: idx >= 0 && idx < entries.length ? idx : 0,
        ),
      );
    }

    // CheckboxGroup
    if (type == 'CheckboxGroup') {
      final rawOptions = setting['options'];
      final options = rawOptions is List ? rawOptions : [];
      final entries = <String>[];
      final entryValues = <String>[];
      for (final opt in options) {
        if (opt is Map) {
          entries.add(opt['label']?.toString() ?? '');
          entryValues.add(opt['value']?.toString() ?? '');
        }
      }
      final curVals =
          savedPref?.multiSelectListPreference?.values ??
          (defaultValue is List
              ? defaultValue.map((e) => e.toString()).toList()
              : <String>[]);
      return SourcePreference(
        key: key,
        sourceId: source.id,
        multiSelectListPreference: MultiSelectListPreference(
          title: label,
          summary: '',
          entries: entries,
          entryValues: entryValues,
          values: curVals,
        ),
      );
    }

    // Text / Default
    final curVal =
        savedPref?.editTextPreference?.value ??
        (defaultValue?.toString() ?? '');
    return SourcePreference(
      key: key,
      sourceId: source.id,
      editTextPreference: EditTextPreference(
        title: label,
        summary: '',
        value: curVal,
        dialogTitle: label,
      ),
    );
  }

  dynamic _getStoredPreference(String key) {
    if (source.id == null) return null;
    try {
      final pref = sourcePreferenceRepository.findByKey(source.id, key);
      if (pref != null) {
        if (pref.switchPreferenceCompat != null) {
          return pref.switchPreferenceCompat!.value;
        }
        if (pref.checkBoxPreference != null) {
          return pref.checkBoxPreference!.value;
        }
        if (pref.editTextPreference != null) {
          return pref.editTextPreference!.value;
        }
        if (pref.listPreference != null) {
          final p = pref.listPreference!;
          if (p.entryValues != null &&
              p.valueIndex != null &&
              p.valueIndex! >= 0 &&
              p.valueIndex! < p.entryValues!.length) {
            return p.entryValues![p.valueIndex!];
          }
          return p.valueIndex;
        }
        if (pref.multiSelectListPreference != null) {
          return pref.multiSelectListPreference!.values;
        }
      }
      final strVal = sourcePreferenceRepository.findStringValueByKey(
        source.id,
        key,
      );
      if (strVal != null && strVal.value != null) {
        try {
          return jsonDecode(strVal.value!);
        } catch (_) {
          return strVal.value;
        }
      }
    } catch (_) {}
    return null;
  }

  void _setStoredPreference(String key, dynamic val) {
    if (source.id == null) return;
    try {
      final pref = sourcePreferenceRepository.findByKey(source.id, key);
      if (pref != null) {
        if (pref.switchPreferenceCompat != null && val is bool) {
          pref.switchPreferenceCompat!.value = val;
        } else if (pref.checkBoxPreference != null && val is bool) {
          pref.checkBoxPreference!.value = val;
        } else if (pref.editTextPreference != null) {
          pref.editTextPreference!.value = val.toString();
        } else if (pref.listPreference != null) {
          final p = pref.listPreference!;
          final idx = p.entryValues?.indexOf(val.toString()) ?? -1;
          if (idx != -1) {
            p.valueIndex = idx;
          }
        } else if (pref.multiSelectListPreference != null && val is List) {
          pref.multiSelectListPreference!.values = val
              .map((e) => e.toString())
              .toList();
        }
        sourcePreferenceRepository.save(pref, source, pref);
      } else {
        final str = val is String ? val : jsonEncode(val);
        final existing = sourcePreferenceRepository.findStringValueByKey(
          source.id,
          key,
        );
        sourcePreferenceRepository.saveStringValue(
          source.id!,
          key,
          str,
          existing,
        );
      }
    } catch (_) {}
  }

  void _deleteStoredPreference(String key) {
    if (source.id == null) return;
    try {
      final existing = sourcePreferenceRepository.findStringValueByKey(
        source.id,
        key,
      );
      if (existing != null) {
        sourcePreferenceRepository.saveStringValue(
          source.id!,
          key,
          '',
          existing,
        );
      }
    } catch (_) {}
  }

  Future<T> _extensionCallAsync<T>(String call) async {
    _init();
    _http.lastFailure = null;
    await (_htmlReady ??= _prepareHtml());
    final result = runtime.evaluate('lnCall(() => extension.$call)');
    if (result.isError) throw Exception(result.stringResult);
    final promised = await runtime.handlePromise(result);
    final response = jsonDecode(promised.stringResult);
    if (response['error'] != null) {
      if (_http.lastFailure != null) throw _http.lastFailure!;
      throw Exception('${source.name}: ${response['error']}');
    }
    return response['value'] as T;
  }
}

/// A failed parser may still return tags for an empty heading and line breaks.
/// Do not store such responses as successfully downloaded chapters.
bool lnReaderChapterHasContent(String chapter) {
  final body = html.parseFragment(chapter);
  for (final node in body.querySelectorAll(
    'script, style, iframe, [data-aa]',
  )) {
    node.remove();
  }
  return (body.text ?? '').replaceAll('\u200b', '').trim().isNotEmpty ||
      body.querySelector('img, svg, image, video, audio') != null;
}
