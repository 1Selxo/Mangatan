import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:http_interceptor/http_interceptor.dart';
import 'package:mangayomi/models/video.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/repositories/settings_repository.dart';
import 'package:mangayomi/services/http/m_client.dart';
import 'package:mangayomi/utils/extensions/string_extensions.dart';
import 'package:mangayomi/ffi/torrent_server_ffi.dart' as libmtorrentserver_ffi;
import 'package:mangayomi/utils/platform_utils.dart';

String _buildQueryString(Map<String, List<String>> parameters) {
  final segments = <String>[];
  parameters.forEach((key, values) {
    for (final value in values) {
      segments.add(
        '${Uri.encodeQueryComponent(key)}=${Uri.encodeQueryComponent(value)}',
      );
    }
  });
  return segments.join('&');
}

List<String> _normalizeHttpUrls(Iterable<String> values) {
  final normalized = <String>[];
  final seen = <String>{};
  for (final value in values) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) continue;
    final uri = Uri.tryParse(trimmed);
    if (uri == null) continue;
    if (uri.scheme != 'http' && uri.scheme != 'https') continue;
    final normalizedValue = uri.toString();
    if (seen.add(normalizedValue)) {
      normalized.add(normalizedValue);
    }
  }
  return normalized;
}

(List<String>, List<String>) _extractMagnetFallbacks(String magnetUrl) {
  final uri = Uri.tryParse(magnetUrl);
  if (uri == null || uri.scheme != 'magnet') {
    return (const [], const []);
  }

  final sources = _normalizeHttpUrls([
    ...uri.queryParametersAll['xs'] ?? const [],
    ...uri.queryParametersAll['as'] ?? const [],
  ]);
  final webseeds = _normalizeHttpUrls(uri.queryParametersAll['ws'] ?? const []);
  return (sources, webseeds);
}

List<String> _mergeTorrentFallbacks(
  Iterable<String> base,
  Iterable<String> discovered,
) {
  return _normalizeHttpUrls([...base, ...discovered]);
}

String _normalizeInfoHash(String hash) =>
    MTorrentServer.normalizeInfoHash(hash);

class MTorrentServer {
  static String normalizeInfoHash(String hash) {
    final clean = hash.trim();
    if (clean.length == 40) return clean.toLowerCase();
    if (clean.length == 32) {
      const base32Chars = 'abcdefghijklmnopqrstuvwxyz234567';
      final lower = clean.toLowerCase();
      int buffer = 0;
      int bitsLeft = 0;
      final bytes = <int>[];
      for (int i = 0; i < lower.length; i++) {
        final val = base32Chars.indexOf(lower[i]);
        if (val < 0) return clean;
        buffer = (buffer << 5) | val;
        bitsLeft += 5;
        if (bitsLeft >= 8) {
          bitsLeft -= 8;
          bytes.add((buffer >> bitsLeft) & 0xFF);
        }
      }
      if (bytes.length == 20) {
        return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      }
    }
    return clean;
  }

  /// The embedded Go server returns {"Torrents":[{"InfoHash": ...}]}.
  /// Older bridge builds returned a bare list using lower camel case.
  static List<String> activeInfoHashes(Object? response) {
    final rows = response is Map
        ? response['Torrents'] ?? response['torrents']
        : response;
    if (rows is! List) return const [];
    final hashes = <String>{};
    for (final row in rows.whereType<Map>()) {
      final value = row['InfoHash'] ?? row['infoHash'];
      if (value is! String) continue;
      final hash = normalizeInfoHash(value);
      if (RegExp(r'^[0-9a-f]{40}$').hasMatch(hash)) hashes.add(hash);
    }
    return hashes.toList();
  }

  final http = MClient.init(reqcopyWith: {'useDartHttpClient': true});
  Future<bool> removeTorrent(String? inforHash) async {
    if (inforHash == null || inforHash.isEmpty) return false;
    final cleanHash = normalizeInfoHash(inforHash);
    try {
      final res = await http.delete(
        Uri.parse("$_baseUrl/torrent/remove?infohash=$cleanHash"),
      );
      if (res.statusCode == 200 || res.statusCode == 202) {
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<List<String>> getActiveTorrents() async {
    try {
      final res = await http.get(Uri.parse("$_baseUrl/torrent/torrents"));
      if (res.statusCode == 200) {
        return activeInfoHashes(jsonDecode(res.body));
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  Future<void> removeAllTorrents() async {
    try {
      final torrents = await getActiveTorrents();
      for (final hash in torrents) {
        await removeTorrent(hash);
      }
    } catch (_) {}
  }

  Future<bool> check() async {
    final server = Uri.tryParse(_baseUrl);
    if (server == null || !server.hasPort || server.port == 0) return false;
    try {
      final res = await http
          .get(server.resolve('/'))
          .timeout(const Duration(seconds: 2));
      // A stale saved port can now belong to another desktop application.
      return res.statusCode == HttpStatus.ok &&
          res.body.startsWith('Torrent server is running');
    } catch (_) {
      return false;
    }
  }

  Future<String> getInfohash(
    String url,
    bool isFilePath, {
    List<String> sources = const [],
    List<String> webseeds = const [],
  }) async {
    final List<int> torrentByte;
    if (isFilePath) {
      torrentByte = await File(url).readAsBytes();
    } else {
      final download = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 45));
      if (download.statusCode != HttpStatus.ok) {
        throw HttpException(
          'Torrent download failed (HTTP ${download.statusCode})',
        );
      }
      torrentByte = download.bodyBytes;
    }
    var request = MultipartRequest('POST', Uri.parse('$_baseUrl/torrent/add'));

    request.files.add(
      MultipartFile.fromBytes('file', torrentByte, filename: 'file.torrent'),
    );
    // MultipartRequest.fields is a map, so repeated keys there would
    // silently discard all but the last URL. Parts without a filename
    // are ordinary form values to Go's ParseMultipartForm.
    request.files.addAll([
      for (final source in sources) MultipartFile.fromString('source', source),
      for (final seed in webseeds) MultipartFile.fromString('webseed', seed),
    ]);
    final response = await http
        .send(request)
        .timeout(const Duration(seconds: 45));
    final body = await response.stream.bytesToString().timeout(
      const Duration(seconds: 45),
    );
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException(
        'Torrent import failed (HTTP ${response.statusCode})',
      );
    }
    final hash = normalizeInfoHash(body);
    if (!RegExp(r'^[0-9a-f]{40}$').hasMatch(hash)) {
      throw const FormatException('Invalid torrent identifier');
    }
    return hash;
  }

  static Future<void>? _pendingStart;

  Future<void> _ensureRunning() => _pendingStart ??= _checkAndStart()
      .whenComplete(() => _pendingStart = null);

  Future<void> _checkAndStart() async {
    if (await check()) return;
    final port = await launchServer();
    if (port <= 0 || port > 65535) {
      throw StateError('The torrent server failed to start');
    }
    // The first magnet request builds its URL immediately. A queued write
    // would otherwise leave it pointing at the previous session's port.
    await settingsRepository.updateLocalState((s) => s.btServerPort = port);
  }

  Future<int> launchServer() async {
    final directory = await StorageProvider().getBtDirectory();
    if (directory == null) {
      throw StateError('The torrent directory is unavailable');
    }
    final config = jsonEncode({
      "path": directory.path,
      "address": "127.0.0.1:0",
    });
    if (isMobile) {
      const channel = MethodChannel(
        'com.kodjodevf.mangayomi.libmtorrentserver',
      );
      return await channel.invokeMethod<int>('start', {"config": config}) ?? 0;
    }
    return Isolate.run(() => libmtorrentserver_ffi.start(config));
  }

  Future<(List<Video>, String?)> getTorrentPlaylist(
    String? url,
    String? archivePath, {
    List<String> sources = const [],
    List<String> webseeds = const [],
  }) async {
    final isFilePath = archivePath?.isNotEmpty ?? false;
    url = isFilePath ? archivePath! : url?.trim();
    if (url == null || url.isEmpty) {
      throw const FormatException('A torrent URL or file is required');
    }
    final isMagnet = url.toLowerCase().startsWith('magnet:?');
    if (isMagnet) url = 'magnet:${url.substring(7)}';
    await _ensureRunning();
    final magnetFallbacks = _extractMagnetFallbacks(url);
    final mergedSources = _mergeTorrentFallbacks(sources, magnetFallbacks.$1);
    final mergedWebseeds = _mergeTorrentFallbacks(webseeds, magnetFallbacks.$2);
    final remoteTorrentSources = !isMagnet && !isFilePath
        ? _normalizeHttpUrls([url])
        : const <String>[];
    final effectiveSources = _mergeTorrentFallbacks(
      mergedSources,
      remoteTorrentSources,
    );
    String finalUrl = "";
    String? infohash;
    if (!isMagnet) {
      infohash = await getInfohash(
        url,
        isFilePath,
        sources: effectiveSources,
        webseeds: mergedWebseeds,
      );
      finalUrl =
          '$_baseUrl/torrent/play?${_buildQueryString({
            'infohash': [infohash],
            if (effectiveSources.isNotEmpty) 'source': effectiveSources,
            if (mergedWebseeds.isNotEmpty) 'webseed': mergedWebseeds,
          })}';
    } else {
      finalUrl =
          '$_baseUrl/torrent/play?${_buildQueryString({
            'magnet': [url],
            if (effectiveSources.isNotEmpty) 'source': effectiveSources,
            if (mergedWebseeds.isNotEmpty) 'webseed': mergedWebseeds,
          })}';
    }

    final playlist = await http
        .get(Uri.parse(finalUrl))
        .timeout(const Duration(seconds: 45));
    if (playlist.statusCode != HttpStatus.ok) {
      throw HttpException(
        'Torrent playlist failed (HTTP ${playlist.statusCode})',
      );
    }
    final masterPlaylist = utf8
        .decode(playlist.bodyBytes)
        .replaceAll('\r\n', '\n');
    final videoList = <Video>[];
    const separator = "#EXTINF:";
    for (var e in masterPlaylist.substringAfter(separator).split(separator)) {
      final fileName = e.substringAfter("-1,").substringBefore("\n");
      if (fileName.isMediaVideo()) {
        var videoUrl = e.substringAfter("\n").substringBefore("\n");
        videoList.add(Video(videoUrl, fileName, videoUrl));
        if (infohash == null || infohash.isEmpty) {
          final h = Uri.tryParse(videoUrl)?.queryParameters['infohash'];
          if (h != null && h.isNotEmpty) {
            infohash = _normalizeInfoHash(h);
          }
        }
      }
    }

    if (infohash == null || infohash.isEmpty) {
      final match = RegExp(
        r'urn:btih:([a-zA-Z0-9]+)',
        caseSensitive: false,
      ).firstMatch(url);
      if (match != null) {
        infohash = _normalizeInfoHash(match.group(1)!);
      }
    }

    return (videoList, infohash);
  }
}

String get _baseUrl {
  final settings = settingsRepository.current;
  final port = settings.btServerPort ?? 0;
  final address = settings.btServerAddress ?? "127.0.0.1";
  return "http://$address:$port";
}
