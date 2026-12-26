import 'dart:convert';
import 'dart:io' show Directory, File, gzip;
import 'dart:typed_data';

import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mangayomi/models/proto/BackupManga.pb.dart';
import 'package:mangayomi/models/proto/BackupMihon.pb.dart';
import 'package:mangayomi/models/proto/DriveSync.pb.dart';
import 'package:mangayomi/services/sync/chimahon_pre_upload_safety_gate.dart';
import 'package:mangayomi/services/sync/chimahon_remote_recovery_store.dart';
import 'package:mangayomi/services/sync/chimahon_sync_codec.dart';
import 'package:mangayomi/services/sync/cross_device_sync_engine.dart';
import 'package:mangayomi/services/sync/cross_device_sync_storage.dart';
import 'package:mangayomi/services/sync/google_drive_sync_storage.dart';

const _codec = ChimahonSyncCodec();
const _epoch = 1700000000000;

void main() {
  late _Drive drive;
  late ChimahonDriveSyncStorage storage;

  setUp(() {
    drive = _Drive();
    storage = ChimahonDriveSyncStorage(
      accessToken: 'mock',
      deviceId: 'desktop',
      client: MockClient(drive.handle),
    );
  });

  test(
    'two-way sync imports Kotlin data and sends just the local edit',
    () async {
      for (final (name, kind, seq) in [
        ('delta', 'delta', 2),
        ('snapshot', 'snap', 1),
      ]) {
        drive.add(
          'v2_${kind}_kotlin_$seq.pb.gz',
          File('test/fixtures/chimahon_drive/$name.pb.gz').readAsBytesSync(),
        );
      }
      final directory = await Directory.systemTemp.createTemp('packet-sync-');
      addTearDown(() => directory.delete(recursive: true));
      final gate = ChimahonPreUploadSafetyGate(
        recoveryStore: FileChimahonRemoteRecoveryStore(directory),
      );
      var local = BackupMihon();
      final engine = CrossDeviceSyncEngine(
        storage: storage,
        exportLocal: () async => local.deepCopy(),
        importMerged: (merged) async {
          local = merged.deepCopy();
        },
        preUpload: (preview) async {
          expect(
            preview.remoteSnapshot!.supportsAuthoritativeDownload,
            isFalse,
          );
          await gate.check(preview);
        },
      );
      await engine.synchronize();
      expect(drive.writes, isEmpty);
      expect(local.backupManga.single.chapters.single.read, isTrue);
      expect(
        local.backupAnime.single.episodes.single.lastSecondSeen,
        Int64(653210),
      );
      expect(local.backupNovels.single.progress, 0.625);

      local.backupManga.single.chapters.single
        ..read = false
        ..bookmark = true
        ..lastPageRead = Int64(43)
        ..lastModifiedAt = Int64(1765432110);
      await engine.synchronize();
      expect(drive.writes, ['POST']);
      final delta = drive.files.last.packet;
      expect(delta.isSnapshot, isFalse);
      expect(delta.mangas, isEmpty);
      expect(delta.episodes, isEmpty);
      expect(delta.novelChapters, isEmpty);
      expect(delta.chapters.single.mangaSource, Int64(9007199254740993));
      expect(delta.chapters.single.lastPageRead, Int64(43));
      expect(delta.chapters.single.bookmark, isTrue);
      expect(delta.chapters.single.updatedAt, Int64(1765432110000));

      // A fresh desktop can reconstruct the result without a local baseline.
      local = BackupMihon();
      await engine.synchronize();
      expect(local.backupManga.single.chapters.single.lastPageRead, Int64(43));
      expect(local.backupManga.single.chapters.single.read, isFalse);
      expect(drive.writes, ['POST']);
    },
  );

  test('reuses only unchanged packets for the same Drive account', () async {
    final cache = ChimahonDrivePacketCache();
    Future<BackupMihon> sync(String account) async {
      // Each sync gets a newly authenticated storage object.
      final current = ChimahonDriveSyncStorage(
        accessToken: 'mock',
        deviceId: 'desktop',
        client: MockClient(drive.handle),
      )..usePacketCache(cache, scope: account);
      return _codec.decode((await current.download())!.bytes).backup;
    }

    final snap = drive.seed(_packet());
    final delta = drive.seed(_packet(seq: 2, page: 5));
    await sync('first');
    expect(drive.downloads, hasLength(2));
    drive.downloads.clear();
    expect(
      (await sync('first')).backupManga.single.chapters.single.lastPageRead,
      Int64(5),
    );
    expect(drive.pages, 2);
    expect(drive.downloads, isEmpty);

    delta.metadata['version'] = '2';
    delta.bytes = gzip.encode(_packet(seq: 2, page: 17).writeToBuffer());
    expect(
      (await sync('first')).backupManga.single.chapters.single.lastPageRead,
      Int64(17),
    );
    expect(drive.downloads, [delta.metadata['id']]);
    drive.downloads.clear();
    drive.files.remove(delta);
    expect((await sync('first')).backupManga.single.chapters, isEmpty);
    expect(drive.downloads, isEmpty);
    await sync('second');
    cache.clear();
    await sync('second');
    expect(drive.downloads, [snap.metadata['id'], snap.metadata['id']]);
    // Even a cache hit must reject incomplete or inconsistent metadata.
    snap.metadata['appProperties'] = {'seq': '99'};
    await expectLater(sync('second'), throwsA(isA<SyncStorageException>()));
    expect(drive.writes, isEmpty);
  });

  test('over-budget packet bodies remain uncached', () async {
    drive.seed(_packet());
    storage.usePacketCache(
      ChimahonDrivePacketCache(maxBytes: 1),
      scope: 'first',
    );
    await storage.download();
    await storage.download();
    expect(drive.downloads, hasLength(2));
  });

  test('paginates mixed Drive data and replays snapshots and deltas', () async {
    drive.pageSize = 2;
    drive.seed(_packet(seq: 3, page: 9));
    drive.seed(_packet(seq: 2, page: 5)).metadata.remove('appProperties');
    drive.seed(_packet(seq: 2, page: 5));
    drive.seed(_packet()).metadata['mimeType'] = 'application/octet-stream';
    drive.add('Mangatan_epub_manifest.json', [1, 2]);
    drive.add('Chimahon_sync.proto.gz', _withLocalManga());

    final remote = (await storage.download())!;
    final manga = _codec.decode(remote.bytes).backup.backupManga.single;
    expect(manga.url, '/remote');
    expect(manga.chapters.single.lastPageRead, Int64(9));
    expect(drive.pages, 3);
    expect(drive.downloads, hasLength(4));
    expect(remote.isCompleteRecovery, isFalse);
    expect(remote.uploadRetainsAllRemoteByteBlobs, isTrue);
    expect(remote.supportsAuthoritativeDownload, isFalse);
    expect(
      remote.requireAuthoritativeDownload,
      throwsA(isA<SyncPartialDownloadException>()),
    );

    final revision = await storage.upload(
      remote.bytes,
      expectedRevision: remote.revision,
    );
    expect(revision, remote.revision);
    expect(drive.pages, 6);
    expect(drive.writes, isEmpty);
  });

  test('bootstraps an empty account with an immutable v2 snapshot', () async {
    expect(await storage.download(), isNull);
    final start = DateTime.now().microsecondsSinceEpoch;
    final rev = await storage.upload(_withLocalManga(), expectedAbsent: true);

    final file = drive.files.single;
    final packet = file.packet;
    expect(packet.isSnapshot, isTrue);
    expect(packet.schemaVersion, 2);
    expect(packet.deviceId, 'desktop');
    expect(packet.seq.toInt(), greaterThanOrEqualTo(start));
    expect(packet.createdAt.toInt(), greaterThanOrEqualTo(start ~/ 1000));
    expect(packet.mangas.single.url, '/local');
    expect(file.metadata['name'], 'v2_snap_desktop_${packet.seq}.pb.gz');
    expect(file.metadata['appProperties'], {
      'kind': 'snap',
      'sv': '2',
      'did': 'desktop',
      'seq': packet.seq.toString(),
      'ts': packet.createdAt.toString(),
    });
    expect(drive.writes, ['POST']);
    final after = (await storage.download())!;
    expect(after.revision, rev);
    expect(_codec.decode(after.bytes).backup.backupManga.single.url, '/local');
  });

  test(
    'appends only the change and advances past visible own sequences',
    () async {
      const seq = 9000000000000000;
      final original = drive.seed(_packet(deviceId: 'desktop', seq: seq));
      final before = List<int>.of(original.bytes);
      final remote = (await storage.download())!;
      final result = await storage.upload(
        _withLocalManga(remote),
        expectedRevision: remote.revision,
      );

      final delta = drive.files.last;
      expect(result, isNot(remote.revision));
      expect(delta.metadata['name'], 'v2_delta_desktop_${seq + 1}.pb.gz');
      expect((delta.metadata['appProperties'] as Map)['kind'], 'delta');
      expect(delta.packet.isSnapshot, isFalse);
      expect(delta.packet.mangas.map((m) => m.url), ['/local']);
      expect(original.bytes, before);
      expect(drive.writes, ['POST']);
    },
  );

  test('legacy alone still uses the existing conditional update', () async {
    final legacy = drive.add('Older_Sync.Proto.Gz', _withLocalManga());
    final remote = (await storage.download())!;
    expect(remote.isCompleteRecovery, isTrue);
    expect(remote.supportsAuthoritativeDownload, isTrue);
    await storage.upload(remote.bytes, expectedRevision: remote.revision);
    expect(drive.writes, ['PUT']);
    expect(legacy.metadata['version'], '2');
    expect(drive.files, hasLength(1));
  });

  for (final initial in ['absent', 'legacy', 'packets']) {
    test(
      'rejects a concurrent packet when the initial state was $initial',
      () async {
        if (initial == 'legacy') {
          drive.add('Chimahon_sync.proto.gz', _withLocalManga());
        }
        if (initial == 'packets') drive.seed(_packet());
        final before = await storage.download();
        drive.seed(_packet(seq: 2, page: 8));
        // A no-op is also conditional on the downloaded generation.
        await expectLater(
          storage.upload(
            before?.bytes ?? _withLocalManga(),
            expectedRevision: before?.revision,
            expectedAbsent: before == null,
          ),
          throwsA(isA<SyncConflictException>()),
        );
        expect(drive.writes, isEmpty);
      },
    );
  }

  test('rejects compaction and replacement during a sync', () async {
    final baseline = drive.seed(_packet());
    final remote = (await storage.download())!;
    baseline.metadata['version'] = '2';
    await expectLater(
      storage.upload(
        _withLocalManga(remote),
        expectedRevision: remote.revision,
      ),
      throwsA(isA<SyncConflictException>()),
    );
    expect(drive.writes, isEmpty);
  });

  test('a concurrent append leaves both writes available for retry', () async {
    drive.seed(_packet());
    final remote = (await storage.download())!;
    drive.afterAppend = () => drive.seed(_packet(seq: 2, page: 12));
    await expectLater(
      storage.upload(
        _withLocalManga(remote),
        expectedRevision: remote.revision,
      ),
      throwsA(isA<SyncConflictException>()),
    );
    final retry = (await storage.download())!;
    final mangas = _codec.decode(retry.bytes).backup.backupManga;
    expect(mangas.map((m) => m.url), unorderedEquals(['/local', '/remote']));
    expect(
      mangas
          .singleWhere((m) => m.url == '/remote')
          .chapters
          .single
          .lastPageRead,
      Int64(12),
    );
    await storage.upload(retry.bytes, expectedRevision: retry.revision);
    expect(drive.writes, ['POST']);
  });

  test(
    'refuses an unconfirmed upload before reporting a new revision',
    () async {
      drive.omitConfirmation = true;
      await expectLater(
        storage.upload(_withLocalManga(), expectedAbsent: true),
        throwsA(isA<SyncStorageException>()),
      );
      expect(drive.writes, ['POST']);
      final retry = (await storage.download())!;
      await storage.upload(retry.bytes, expectedRevision: retry.revision);
      expect(drive.writes, ['POST']);
    },
  );

  for (final problem in [
    'corrupt',
    'metadata',
    'schema',
    'identity',
    'incomplete',
    'pagination',
  ]) {
    test('rejects $problem without falling back to legacy data', () async {
      final file = drive.seed(_packet());
      drive.add('Chimahon_sync.proto.gz', _withLocalManga());
      switch (problem) {
        case 'corrupt':
          file.bytes = [1, 2, 3];
        case 'metadata':
          file.metadata['appProperties'] = {'seq': '999'};
        case 'schema':
          file.bytes = gzip.encode(
            (_packet()..schemaVersion = 3).writeToBuffer(),
          );
        case 'identity':
          drive.seed(_packet(page: 22));
        case 'incomplete':
          drive.incompleteSearch = true;
        case 'pagination':
          drive.repeatToken = true;
      }
      await expectLater(
        storage.download(),
        throwsA(isA<SyncStorageException>()),
      );
      expect(drive.writes, isEmpty);
    });
  }

  test(
    'a packet removed during download signals a retryable conflict',
    () async {
      drive.seed(_packet());
      drive.mediaStatus = 404;
      await expectLater(
        storage.download(),
        throwsA(isA<SyncConflictException>()),
      );
      expect(drive.writes, isEmpty);
    },
  );
}

Uint8List _withLocalManga([RemoteSyncSnapshot? remote]) {
  final backup = remote == null
      ? BackupMihon()
      : _codec.decode(remote.bytes).backup;
  backup.backupManga.add(
    BackupManga(
      source: Int64(42),
      title: 'Local',
      url: '/local',
      favorite: true,
      lastModifiedAt: Int64(_epoch ~/ 1000),
    ),
  );
  return _codec.encode(backup, format: ChimahonSyncWireFormat.gzipProtobuf);
}

// Use the generated wire messages and a separate gzip implementation for both
// input fixtures and output checks. Kotlin omits a default schemaVersion of 2.
DriveDeltaPacket _packet({
  String deviceId = 'android',
  int seq = 1,
  int? page,
}) {
  final timestamp = Int64(_epoch + seq % 1000 * 1000);
  return DriveDeltaPacket(
    deviceId: deviceId,
    seq: Int64(seq),
    createdAt: timestamp,
    isSnapshot: page == null,
    mangas: [
      if (page == null)
        DriveMangaOp(
          source: Int64(42),
          url: '/remote',
          title: 'Remote',
          favorite: true,
          favoriteUpdatedAt: timestamp,
          updatedAt: timestamp,
        ),
    ],
    chapters: [
      if (page != null)
        DriveChapterOp(
          mangaSource: Int64(42),
          mangaUrl: '/remote',
          url: '/chapter',
          name: 'Chapter one',
          chapterNumber: 1,
          lastPageRead: Int64(page),
          updatedAt: timestamp,
        ),
    ],
  );
}

class _File {
  _File(this.metadata, this.bytes);

  final Map<String, dynamic> metadata;
  List<int> bytes;
  DriveDeltaPacket get packet =>
      DriveDeltaPacket.fromBuffer(gzip.decode(bytes));
}

class _Drive {
  final files = <_File>[];
  final downloads = <String>[];
  final writes = <String>[];
  int pages = 0;
  int pageSize = 1000;
  bool incompleteSearch = false;
  bool repeatToken = false;
  bool omitConfirmation = false;
  int mediaStatus = 200;
  void Function()? afterAppend;

  _File add(String name, List<int> bytes) {
    final file = _File({
      'id': 'id-${files.length}',
      'name': name,
      'modifiedTime': DateTime.utc(
        2026,
        2,
        1,
        0,
        files.length,
      ).toIso8601String(),
      'version': '1',
    }, bytes);
    files.add(file);
    return file;
  }

  _File seed(DriveDeltaPacket packet) {
    final kind = packet.isSnapshot ? 'snap' : 'delta';
    final file = add(
      'v2_${kind}_${packet.deviceId}_${packet.seq}.pb.gz',
      gzip.encode(packet.writeToBuffer()),
    );
    file.metadata['appProperties'] = {
      'sv': '2',
      'did': packet.deviceId,
      'seq': packet.seq.toString(),
      'kind': kind,
      'ts': packet.createdAt.toString(),
    };
    return file;
  }

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path;
    final query = request.url.queryParameters;
    if (request.method == 'GET' && path == '/drive/v3/files') {
      pages++;
      expect(query['spaces'], 'appDataFolder');
      expect(query['q'], 'trashed = false');
      expect(query['fields'], contains('appProperties'));
      final start = int.parse(query['pageToken'] ?? '0');
      return _json({
        'incompleteSearch': incompleteSearch,
        'files': files
            .skip(start)
            .take(pageSize)
            .map((f) => f.metadata)
            .toList(),
        if (repeatToken)
          'nextPageToken': '0'
        else if (start + pageSize < files.length)
          'nextPageToken': (start + pageSize).toString(),
      });
    }

    if (request.method != 'GET') writes.add(request.method);
    if (request.method == 'POST') {
      expect(path, '/upload/drive/v3/files');
      expect(query['uploadType'], 'multipart');
      expect(request.headers['if-match'], isNull);
      final (metadata, bytes) = _multipart(request, 'application/gzip');
      expect(metadata['mimeType'], 'application/gzip');
      expect(metadata['parents'], ['appDataFolder']);
      final file = add(metadata['name'] as String, bytes);
      file.metadata.addAll(metadata);
      afterAppend?.call();
      final response = {...file.metadata};
      if (omitConfirmation) response.remove('appProperties');
      return _json(response);
    }

    final id = request.url.pathSegments.last;
    final file = files.singleWhere((f) => f.metadata['id'] == id);
    if (query['alt'] == 'media') {
      expect(request.method, 'GET');
      expect(
        path,
        file.metadata['name'].startsWith('v2_')
            ? '/drive/v3/files/$id'
            : '/drive/v2/files/$id',
      );
      downloads.add(id);
      return http.Response.bytes(file.bytes, mediaStatus);
    }
    if (request.method == 'PUT') {
      expect(path, '/upload/drive/v2/files/$id');
      expect(request.headers['if-match'], '"legacy-etag"');
      file.metadata['version'] = '2';
      file.bytes = _multipart(request, 'application/x-gzip').$2;
    } else {
      expect(request.method, 'GET');
      expect(path, '/drive/v2/files/$id');
    }
    return _json({
      'id': id,
      'title': file.metadata['name'],
      'version': file.metadata['version'],
      'etag': '"legacy-etag"',
      'labels': {'trashed': false},
      'appDataContents': true,
      'properties': [
        {'key': 'deviceId', 'visibility': 'PRIVATE', 'value': 'desktop'},
      ],
    });
  }

  (Map<String, dynamic>, List<int>) _multipart(
    http.Request request,
    String mime,
  ) {
    final boundary = request.headers['content-type']!.split('boundary=').last;
    final body = latin1.decode(request.bodyBytes);
    final parts = body.split('\r\n--$boundary');
    expect(parts, hasLength(3));
    final metadata = parts.first.split('\r\n\r\n').last;
    final header = '\r\nContent-Type: $mime\r\n\r\n';
    expect(parts[1], startsWith(header));
    return (
      jsonDecode(metadata) as Map<String, dynamic>,
      latin1.encode(parts[1].substring(header.length)),
    );
  }

  http.Response _json(Map<String, dynamic> data) =>
      http.Response(jsonEncode(data), 200);
}
