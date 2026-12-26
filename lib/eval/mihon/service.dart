import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:mangayomi/services/fetch_sources_list.dart'
    show filtersFromJson;
import 'package:mangayomi/eval/http_response_extensions.dart';
import 'package:mangayomi/eval/model/filter.dart';
import 'package:mangayomi/eval/model/m_chapter.dart';
import 'package:mangayomi/eval/model/m_manga.dart';
import 'package:mangayomi/eval/model/m_pages.dart';
import 'package:mangayomi/eval/model/source_preference.dart';
import 'package:mangayomi/eval/mihon/bridge_http_client.dart';
import 'package:mangayomi/eval/mihon/bridge_protocol.dart';
import 'package:mangayomi/eval/mihon/image_proxy.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/page.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/utils/chapter_recognition.dart';
import 'package:mangayomi/models/video.dart';
import 'package:mangayomi/services/http/m_client.dart';
import 'package:mangayomi/services/mihon_source_preferences.dart';
import 'package:mangayomi/services/http/cf_proxy_store.dart';

import '../../models/manga.dart';
import '../interface.dart';
import 'models.dart';

import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/utils/constant.dart';
import 'package:mangayomi/repositories/settings_repository.dart';

/// Some Mihon sources return memo data without repeating the requested slug.
/// The memo enriches that address; storing it alone loses the work on refresh.
String resolveMihonDetailUrl(String requestedUrl, String? returnedUrl) {
  const memoMarker = '|mangayomi-memo|';
  final returned = returnedUrl?.trim() ?? '';
  if (returned.isEmpty) return requestedUrl;
  if (returned.startsWith(memoMarker)) {
    final base = requestedUrl.split(memoMarker).first;
    return base.isEmpty ? requestedUrl : '$base$returned';
  }
  return returned;
}

class MihonExtensionService implements ExtensionService {
  late String androidProxyServer;
  @override
  late Source source;
  late final http.Client client;
  final Map<String, String>? requestHeaders;
  final bool _ownsClient;

  MihonExtensionService(
    this.source,
    this.androidProxyServer, {
    http.Client? client,
    this.requestHeaders,
  }) : _ownsClient = client == null {
    this.client = client ?? _createClient();
  }

  @override
  void dispose() {
    if (_ownsClient) client.close();
  }

  bool get _usesLoopbackBridge => isLoopbackMihonBridge(androidProxyServer);

  String? _resolveBridgeMediaUrl(String? mediaUrl) => mediaUrl == null
      ? null
      : resolveMihonMediaUrl(androidProxyServer, mediaUrl);

  http.Client _createClient() {
    final httpClient = HttpClient();
    httpClient.findProxy = (_) => 'DIRECT';
    httpClient.connectionTimeout = const Duration(seconds: 10);
    httpClient.idleTimeout = const Duration(seconds: 15);
    return IOClient(httpClient);
  }

  Future<http.Response> _postDalvik({Object? body}) async {
    // The pinned APKBridge DataBody rejects unknown top-level fields. Source
    // selection travels in mihonPreferencePayload's bridge context instead.
    Future<http.Response> send(Map<String, String>? requestHeaders) =>
        postMihonBridge(
          client,
          mihonBridgeDalvikUri(androidProxyServer),
          body: body,
          headers: requestHeaders,
          retryTransientFailures: _usesLoopbackBridge,
        );
    // The headers tell the server where this app's WebViews are, so the
    // WebView host must be running before they are read.
    if (!Platform.isLinux && cfPort == 0) {
      await webviewServer();
    }
    var response = await send(getCookie());
    if (_isForbiddenResponse(response)) {
      final proxyUrl = requestHeaders == null
          ? CfProxyStore.url.trim()
          : (requestHeaders!['cf-proxy-url'] ?? '').trim();
      if (proxyUrl.isNotEmpty &&
          await solveWithCfProxy(proxyUrl, source.baseUrl!)) {
        response = await send(getCookie());
      } else if (!Platform.isLinux && cfPort > 0 && source.baseUrl != null) {
        // No proxy configured: let this app's WebView solve the challenge,
        // then retry with the cookies it stored.
        try {
          final resolveRes = await client.post(
            Uri.parse('http://127.0.0.1:$cfPort/resolve_cf'),
            body: jsonEncode({'url': source.baseUrl!}),
          );
          if (resolveRes.statusCode == 200) {
            final data = jsonDecode(resolveRes.body) as Map<String, dynamic>;
            if (data['result'] == true) {
              response = await send(getCookie());
            }
          }
        } catch (_) {}
      }
    }
    return response;
  }

  @override
  Map<String, String> getHeaders() {
    return source.headers != null && source.headers!.isNotEmpty
        ? (jsonDecode(source.headers!) as Map?)?.toMapStringString ?? {}
        : {};
  }

  @override
  bool get supportsLatest {
    return source.supportLatest ?? false;
  }

  @override
  String get sourceBaseUrl {
    return source.baseUrl!;
  }

  @override
  Future<MPages> getPopular(int page) async {
    final name = source.itemType == ItemType.anime ? "Anime" : "Manga";
    final res = await _postDalvik(
      body: {
        "method": "getPopular$name",
        "page": mihonCataloguePage(page),
        "search": "",
        "preferences": mihonPreferencePayload(source, getSourcePreferences()),
        "data": source.sourceCode,
      },
    );
    final data = _checkedJson(res) as Map<String, dynamic>;
    final pages = MangaPages.fromJson(data, source.itemType);
    return MPages(
      list: pages.list
          .map(
            (e) => MManga(
              name: e.title,
              link: e.url,
              artist: e.artist,
              author: e.author,
              description: e.description,
              genre: e.genre,
              status: e.status,
              imageUrl: _resolveBridgeMediaUrl(e.thumbnailUrl),
              chapters: [],
            ),
          )
          .toList(),
      hasNextPage: pages.hasNextPage,
    );
  }

  @override
  Future<MPages> getLatestUpdates(int page) async {
    final name = source.itemType == ItemType.anime ? "Anime" : "Manga";
    final res = await _postDalvik(
      body: {
        "method": "getLatest$name",
        "page": mihonCataloguePage(page),
        "search": "",
        "preferences": mihonPreferencePayload(source, getSourcePreferences()),
        "data": source.sourceCode,
      },
    );
    final data = _checkedJson(res) as Map<String, dynamic>;
    final pages = MangaPages.fromJson(data, source.itemType);
    return MPages(
      list: pages.list
          .map(
            (e) => MManga(
              name: e.title,
              link: e.url,
              artist: e.artist,
              author: e.author,
              description: e.description,
              genre: e.genre,
              status: e.status,
              imageUrl: _resolveBridgeMediaUrl(e.thumbnailUrl),
              chapters: [],
            ),
          )
          .toList(),
      hasNextPage: pages.hasNextPage,
    );
  }

  @override
  Future<MPages> search(String query, int page, List<dynamic> filters) async {
    final name = source.itemType == ItemType.anime ? "Anime" : "Manga";
    final res = await _postDalvik(
      body: {
        "method": "getSearch$name",
        "page": mihonCataloguePage(page),
        "search": query,
        "filterList": _convertFilters(filters),
        "preferences": mihonPreferencePayload(source, getSourcePreferences()),
        "data": source.sourceCode,
      },
    );
    final data = _checkedJson(res) as Map<String, dynamic>;
    final pages = MangaPages.fromJson(data, source.itemType);
    return MPages(
      list: pages.list
          .map(
            (e) => MManga(
              name: e.title,
              link: e.url,
              artist: e.artist,
              author: e.author,
              description: e.description,
              genre: e.genre,
              status: e.status,
              imageUrl: _resolveBridgeMediaUrl(e.thumbnailUrl),
              chapters: [],
            ),
          )
          .toList(),
      hasNextPage: pages.hasNextPage,
    );
  }

  @override
  Future<MManga> getDetail(String url) async {
    final name = source.itemType == ItemType.anime ? "Anime" : "Manga";
    final res = await _postDalvik(
      body: {
        "method": "getDetails$name",
        if (source.itemType == ItemType.manga) "mangaData": {"url": url},
        if (source.itemType == ItemType.anime) "animeData": {"url": url},
        "preferences": mihonPreferencePayload(source, getSourcePreferences()),
        "data": source.sourceCode,
      },
    );
    final data = _checkedJson(res) as Map<String, dynamic>;
    final detail = _animeOrManga(data)
      ..link = resolveMihonDetailUrl(url, data['url'] as String?);
    if (source.itemType == ItemType.anime && detail.animeFetchType == 0) {
      detail.seasons = await getSeasonList(data);
    } else {
      detail.chapters = await getChapterList(url);
    }
    return detail;
  }

  MManga _animeOrManga(Map<String, dynamic> data) {
    return MManga(
      name: data['title'],
      link: data['url'],
      artist: data['artist'],
      author: data['author'],
      description: data['description'],
      genre:
          (data['genre'] as String?)
              ?.split(',')
              .map((e) => e.toString())
              .toList() ??
          [],
      status: switch (data['status'] as int?) {
        1 => Status.ongoing,
        2 => Status.completed,
        4 => Status.publishingFinished,
        5 => Status.canceled,
        6 => Status.onHiatus,
        _ => Status.unknown,
      },
      imageUrl: _resolveBridgeMediaUrl(data['thumbnail_url'] as String?),
      animeFetchType: switch (data['fetch_type']) {
        'Seasons' || 0 => 0,
        'Episodes' || 1 => 1,
        _ => null,
      },
      seasonNumber: (data['season_number'] as num?)?.toDouble(),
      backgroundUrl: _resolveBridgeMediaUrl(data['background_url'] as String?),
      chapters: [],
    );
  }

  Future<List<MManga>> getSeasonList(Map<String, dynamic> anime) async {
    final res = await _postDalvik(
      body: {
        'method': 'getSeasonList',
        'animeData': anime,
        'preferences': mihonPreferencePayload(source, getSourcePreferences()),
        'data': source.sourceCode,
      },
    );
    final data = _checkedJson(res);
    if (data is! List) {
      throw StateError(
        'The extension server does not support seasons. Update the server and try again.',
      );
    }
    return data.map((e) => _animeOrManga(e as Map<String, dynamic>)).toList();
  }

  Future<List<MChapter>> getChapterList(String url) async {
    final res = await _postDalvik(
      body: {
        "method": source.itemType == ItemType.anime
            ? "getEpisodeList"
            : "getChapterList",
        if (source.itemType == ItemType.manga) "mangaData": {"url": url},
        if (source.itemType == ItemType.anime) "animeData": {"url": url},
        "preferences": mihonPreferencePayload(source, getSourcePreferences()),
        "data": source.sourceCode,
      },
    );
    final data = _checkedJson(res) as List;
    return data
        .map(
          (e) => MChapter(
            name: e['name'],
            url: e['url'],
            dateUpload:
                (e['date_upload'] as int?)?.toString() ??
                DateTime.now().millisecondsSinceEpoch.toString(),
            scanlator: e['scanlator'],
            isFiller: e['fillermark'] as bool?,
            description: e['summary'] as String?,
            thumbnailUrl: _resolveBridgeMediaUrl(e['preview_url'] as String?),
            chapterNumber: normalizeSourceChapterNumber(
              (e[source.itemType == ItemType.anime
                          ? 'episode_number'
                          : 'chapter_number']
                      as num?)
                  ?.toDouble(),
            ),
          ),
        )
        .toList();
  }

  Future<String> getMangaWebViewUrl(Manga manga) async {
    final isAnime = source.itemType == ItemType.anime;
    final mediaData = {
      'url': manga.link,
      'title': manga.name,
      'artist': manga.artist,
      'author': manga.author,
      'description': manga.description,
      'genre': manga.genre?.join(', '),
      'thumbnail_url': manga.imageUrl,
      'initialized': true,
    };
    final res = await _postDalvik(
      body: {
        'method': isAnime ? 'getAnimeUrl' : 'getMangaUrl',
        isAnime ? 'animeData' : 'mangaData': mediaData,
        'preferences': mihonPreferencePayload(source, getSourcePreferences()),
        'data': source.sourceCode,
      },
    );
    return _checkedJson(res) as String;
  }

  Future<String> getChapterWebViewUrl(Chapter chapter) async {
    final isAnime = source.itemType == ItemType.anime;
    final chapterData = {
      'url': chapter.url,
      'name': chapter.name,
      'date_upload': int.tryParse(chapter.dateUpload ?? ''),
      isAnime ? 'episode_number' : 'chapter_number': chapter.chapterNumber,
      'scanlator': chapter.scanlator,
    };
    final res = await _postDalvik(
      body: {
        'method': isAnime ? 'getEpisodeUrl' : 'getChapterUrl',
        isAnime ? 'episodeData' : 'chapterData': chapterData,
        'preferences': mihonPreferencePayload(source, getSourcePreferences()),
        'data': source.sourceCode,
      },
    );
    return _checkedJson(res) as String;
  }

  @override
  Future<List<PageUrl>> getPageList(String url) async {
    final res = await _postDalvik(
      body: {
        "method": "getPageList",
        "chapterData": {"url": url},
        "preferences": mihonPreferencePayload(source, getSourcePreferences()),
        "data": source.sourceCode,
      },
    );
    final data = _checkedJson(res) as List;
    final pages = data
        .map(
          (e) => PageUrl(
            resolveMihonImageUrl(
              androidProxyServer,
              e['imageUrl']?.toString() ?? '',
            ),
            // Bridges that return direct image URLs (rather than proxy
            // tokens) also return the request headers those URLs need.
            headers: switch (e['headers']) {
              final Map headers => {
                for (final entry in headers.entries)
                  if (entry.value != null)
                    entry.key.toString(): entry.value.toString(),
              },
              _ => null,
            },
          ),
        )
        .toList();
    if (source.headers == null && source.isAdded == true) {
      await _retryMissingImageHeaders(pages);
    }
    return pages;
  }

  // A few extensions fetch configuration from their website in headers().
  // Installation may have happened offline. Only retry for direct images of
  // that origin. The bridge supplies its own credentials for proxied pages.
  Future<void> _retryMissingImageHeaders(List<PageUrl> pages) async {
    final base = Uri.tryParse(source.baseUrl ?? '');
    if (base == null ||
        !base.hasAuthority ||
        !{'http', 'https'}.contains(base.scheme)) {
      return;
    }
    final direct = pages.where((page) {
      if (page.headers != null || isTransientMihonImageUrl(page.url)) {
        return false;
      }
      final image = Uri.tryParse(page.url);
      return image != null &&
          image.hasAuthority &&
          image.scheme == base.scheme &&
          image.userInfo.isEmpty &&
          image.origin == base.origin;
    }).toList();
    if (direct.isEmpty) return;
    try {
      final result = await _postDalvik(
        body: {
          'method': 'headersManga',
          'data': source.sourceCode,
          'preferences': mihonPreferencePayload(source, getSourcePreferences()),
        },
      ).timeout(const Duration(seconds: 8));
      final data = _checkedJson(result);
      if (data is! List || data.isEmpty || data.length.isOdd) return;
      final headers = <String, String>{
        for (var i = 0; i < data.length; i += 2)
          data[i].toString(): data[i + 1].toString(),
      };
      for (final page in direct) {
        page.headers = headers;
      }
    } catch (_) {
      // Keep working URLs from the page list on a second failure.
    }
  }

  @override
  Future<List<Video>> getVideoList(String url) async {
    final res = await _postDalvik(
      body: {
        "method": "getVideoList",
        "episodeData": {"url": url},
        "preferences": mihonPreferencePayload(source, getSourcePreferences()),
        "data": source.sourceCode,
      },
    );
    final data = _checkedJson(res) as List;
    final videos = <Video>[];
    for (final e in data) {
      if (e is! Map) continue;
      // Extension lib 16 can leave videoUrl empty and give only url, and a
      // hoster's qualities may come without a quality label.
      final videoUrl = e['videoUrl']?.toString().trim() ?? '';
      final rawUrl = e['url']?.toString().trim() ?? '';
      final effectiveUrl = (videoUrl.isNotEmpty && videoUrl != 'null')
          ? videoUrl
          : rawUrl;
      if (effectiveUrl.isEmpty || effectiveUrl == 'null') continue;
      final originalUrl = (rawUrl.isNotEmpty && rawUrl != 'null')
          ? rawUrl
          : effectiveUrl;
      final rawQuality = e['quality']?.toString().trim() ?? '';
      final rawTitle = e['videoTitle']?.toString().trim() ?? '';
      final quality = rawQuality.isNotEmpty
          ? rawQuality
          : (rawTitle.isNotEmpty ? rawTitle : 'Default');

      final tempHeaders =
          e['headers']?['namesAndValues\$okhttp'] as List<dynamic>?;
      final Map<String, String> headers = {};
      if (tempHeaders != null) {
        for (var i = 0; i + 1 < tempHeaders.length; i += 2) {
          headers[tempHeaders[i].toString()] = tempHeaders[i + 1].toString();
        }
      } else if (e['headers'] is Map) {
        (e['headers'] as Map).forEach((k, v) {
          if (k != null && v != null && k != 'namesAndValues\$okhttp') {
            headers[k.toString()] = v.toString();
          }
        });
      }
      videos.add(
        Video(
          _resolveBridgeMediaUrl(effectiveUrl) ?? '',
          quality,
          originalUrl,
          headers: headers,
          audios:
              (e['audioTracks'] as List?)
                  ?.map(
                    (e) => Track(
                      file: _resolveBridgeMediaUrl(
                        (e['file'] ?? e['url'])?.toString(),
                      ),
                      label: e['label']?.toString(),
                      language: (e['language'] ?? e['lang'])?.toString(),
                    ),
                  )
                  .toList() ??
              [],
          subtitles:
              (e['subtitleTracks'] as List?)
                  ?.map(
                    (e) => Track(
                      file: _resolveBridgeMediaUrl(
                        (e['file'] ?? e['url'])?.toString(),
                      ),
                      label: e['label']?.toString(),
                      language: (e['language'] ?? e['lang'])?.toString(),
                    ),
                  )
                  .toList() ??
              [],
        ),
      );
    }
    return videos;
  }

  @override
  Future<String> getHtmlContent(String name, String url) async {
    return "";
  }

  @override
  Future<String> cleanHtmlContent(String html) async {
    return html;
  }

  @override
  FilterList getFilterList() {
    return source.getFilterList() ?? FilterList([]);
  }

  /// The filters as the extension gives them now, rather than as stored when
  /// it was installed. Some extensions load part of their filters from the
  /// site in the background after the first request (Keiyoushi's "Tap
  /// 'Reset' to load filters"); Mihon's Reset asks again, and so does this.
  Future<FilterList?> fetchFilterList() async {
    final name = source.itemType == ItemType.anime ? "Anime" : "Manga";
    final res = await _postDalvik(
      body: {
        "method": "filters$name",
        "data": source.sourceCode,
        "preferences": mihonPreferencePayload(source, getSourcePreferences()),
      },
    );
    final data = _checkedJson(res);
    if (data is! List) return null;
    return FilterList(filtersFromJson(data));
  }

  @override
  List<SourcePreference> getSourcePreferences() {
    return decodeMihonSourcePreferences(source.preferenceList);
  }

  Map<String, Object>? _choiceFilter(Object? filter) => switch (filter) {
    CheckBoxFilter() => {
      'name': filter.name,
      'stateBoolean': filter.state,
      'type': 'CheckBoxFilter',
    },
    TriStateFilter() => {
      'name': filter.name,
      'stateInt': filter.state,
      'type': 'TriStateFilter',
    },
    SelectFilter() => {
      'name': filter.name,
      'stateInt': filter.state,
      'type': 'SelectFilter',
    },
    _ => null,
  };

  List<Map<String, Object>> _convertFilters(List<dynamic> filters) => [
    for (final filter in filters)
      if (filter is TextFilter)
        {'name': filter.name, 'stateString': filter.state, 'type': 'TextFilter'}
      else if (filter is GroupFilter)
        {
          'name': filter.name,
          'stateList': [
            for (final child in filter.state) ?_choiceFilter(child),
          ],
          'type': 'GroupFilter',
        }
      else if (filter is CheckBoxFilter)
        // Only JGroupFilter has stateBoolean. For standalone checkboxes the
        // manga and anime bridges both read it from the first stateList entry.
        {
          'name': filter.name,
          'stateList': [_choiceFilter(filter)],
          'type': 'CheckBoxFilter',
        }
      else if (filter is SortFilter)
        {
          'name': filter.name,
          'stateSort': {
            'ascending': filter.state.ascending,
            'index': filter.state.index,
          },
          'type': 'SortFilter',
        }
      else
        ?_choiceFilter(filter),
  ];

  Map<String, String> getCookie() {
    if (requestHeaders != null) {
      return {...requestHeaders!, 'source-base-url': ?source.baseUrl};
    }

    // A browser User-Agent: extensions validate it, and an empty setting
    // must not reach them.
    final rawUa = settingsRepository
        .field((s) => s.userAgentProperty())
        ?.trim();
    final userAgent = (rawUa != null && rawUa.isNotEmpty)
        ? rawUa
        : defaultUserAgent;
    final cfProxyUrl = CfProxyStore.url.trim();
    return {
      ...MClient.getCookiesPref(source.baseUrl!),
      'user-agent': userAgent,
      // Which source of the extension this call is for. The id sent alongside
      // it is a Dart hashCode of the original one (see ExtensionStoreService),
      // which the server cannot reproduce on the JVM, so an extension holding
      // several sources would otherwise always resolve to the same one.
      'source-base-url': ?source.baseUrl,
      // Lets an extension server that supports it solve the challenge itself,
      // which is better placed than the retry below: it owns the request and
      // its cookie jar. Servers that don't support it ignore the header.
      if (cfProxyUrl.isNotEmpty) 'cf-proxy-url': cfProxyUrl,
      // Where the server reaches this app's WebViews, and the secret it must
      // present: extension WebViews then run here as real WebViews.
      if (!Platform.isLinux && cfPort > 0) ...{
        'x-mangayomi-webview-port': cfPort.toString(),
        'x-mangayomi-webview-token': webviewBridgeToken,
      },
    };
  }

  /// Extension requests run outside MClient, so a bridge 403 gets its own
  /// best-effort bypass retry. The bridge reports only the status, so a 403 is
  /// never presented to the user as proof of a Cloudflare challenge.
  bool _isForbiddenResponse(http.Response response) {
    final parsed = _parseJson(response);
    // Not JSON: hasError() reports the malformed-response case itself.
    if (!parsed.isValid) return false;
    final decoded = parsed.value;
    return decoded is Map<String, dynamic> &&
        decoded['error'] != null &&
        decoded['code'] == 403;
  }
}

/// A response body parsed as JSON, or a note that it is not valid JSON.
final class _ParsedBody {
  const _ParsedBody(this.value) : isValid = true;
  const _ParsedBody.invalid() : value = null, isValid = false;

  final Object? value;
  final bool isValid;
}

/// Each response is checked for a Cloudflare block, checked for an error and
/// then read, and its body can be large. Parse it once for all three. The
/// parsed value is only ever read, never modified.
final _parsedBodies = Expando<_ParsedBody>('mihonParsedBody');

_ParsedBody _parseJson(http.Response response) =>
    _parsedBodies[response] ??= () {
      try {
        return _ParsedBody(jsonDecode(mihonResponseBody(response)));
      } catch (_) {
        return const _ParsedBody.invalid();
      }
    }();

/// [hasError] followed by the response's JSON value.
Object? _checkedJson(http.Response response) {
  hasError(response);
  return _parseJson(response).value;
}

void hasError(http.Response response) {
  Map<String, dynamic>? decoded;
  final parsed = _parseJson(response);
  if (parsed.isValid) {
    if (parsed.value is Map<String, dynamic>) {
      decoded = parsed.value as Map<String, dynamic>;
    }
  } else {
    // Not valid JSON - the Android extension bridge (the device/emulator
    // configured in Settings > Browse > Extension Server) returned something
    // other than the expected response, most likely because it crashed, was
    // unreachable, or dropped the connection mid-response. Say so clearly
    // instead of letting the caller's own jsonDecode() on the same empty/
    // malformed body fail moments later with a bare "Unexpected end of
    // input" that gives no indication of the actual cause.
    if (response.body.trim().isEmpty) {
      throw "The Android extension bridge server returned an empty response "
          "(HTTP ${response.statusCode}). Check that the device/emulator set "
          "in Settings > Browse > Extension Server is running and reachable.";
    }
    throw "The Android extension bridge server returned an unexpected "
        "response (HTTP ${response.statusCode}): ${response.body}";
  }

  final errorMessage = decoded?['error'];
  final code = decoded?['code'];
  if (errorMessage != null && code != null) {
    throw "$errorMessage \n\n\nstatusCode: $code";
  }
}
