import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/main.dart' as app;
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/source.dart' show SourceSchema;
import 'package:mangayomi/repositories/db_write_queue.dart';
import 'package:mangayomi/services/torrent_server.dart';

import '../test_utils/isar_library.dart';

class _LocalTorrentServer extends MTorrentServer {
  _LocalTorrentServer(this.server);
  final HttpServer server;
  int launches = 0;

  @override
  Future<int> launchServer() async {
    launches++;
    return server.port;
  }
}

void main() {
  test('concurrent first requests use the new port and retain every fallback', () async {
    final temp = await Directory.systemTemp.createTemp('torrent-start-');
    addTearDown(() => temp.delete(recursive: true));
    await Isar.initializeIsarCore(
      libraries: {Abi.current(): await isarTestLibraryPath()},
    );
    app.isar = await Isar.open([
      SettingsSchema,
      SourceSchema,
    ], directory: temp.path);
    dbWriteQueue.reset();
    addTearDown(() => app.isar.close(deleteFromDisk: true));
    app.isar.writeTxnSync(
      () => app.isar.settings.putSync(Settings()..updatedAt = 42),
    );

    final listener = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => listener.close(force: true));
    const hash = '4c811ca573a16a00f742512f58900609b2de4190';
    const magnet = 'magnet:?xt=urn:btih:$hash';
    final uploads = <String>[];
    final playlists = <String>[];
    var health = 'Another app';
    listener.listen((request) async {
      if (request.uri.path == '/') {
        request.response.write(health);
      } else if (request.uri.path == '/torrent/add') {
        uploads.add(await utf8.decoder.bind(request).join());
        request.response.write(hash);
      } else if (request.uri.path == '/torrent/play') {
        playlists.add(request.uri.queryParameters['magnet'] ?? '');
        request.response.add(
          utf8.encode(
            '#EXTM3U\n#EXTINF:-1,音楽.mp4\nhttp://127.0.0.1:${listener.port}/torrent/stream?infohash=$hash&file=m.mp4\n',
          ),
        );
      }
      await request.response.close();
    });
    final client = _LocalTorrentServer(listener);
    final second = _LocalTorrentServer(listener);
    final results = await Future.wait([
      client.getTorrentPlaylist(magnet, null),
      second.getTorrentPlaylist('  MAGNET:?xt=urn:btih:$hash  ', null),
    ]);
    expect(client.launches + second.launches, 1);
    expect(playlists, [magnet, magnet]);
    expect(results.first.$1.single.quality, '音楽.mp4');
    expect(results.first.$2, hash);
    expect(app.isar.settings.getSync(227)!.updatedAt, 42);
    expect(await client.check(), isFalse);
    health = 'Torrent server is running - Optimized version';
    expect(await client.check(), isTrue);

    final file = await File('${temp.path}/file.torrent').writeAsString('test');
    final sources = ['https://a.test/file', 'https://b.test/file'];
    final seeds = ['https://a.test/seed', 'https://b.test/seed'];
    expect(
      await client.getInfohash(
        file.path,
        true,
        sources: sources,
        webseeds: seeds,
      ),
      hash,
    );
    for (final url in [...sources, ...seeds]) {
      expect(uploads.single, contains(url));
    }
  });
}
