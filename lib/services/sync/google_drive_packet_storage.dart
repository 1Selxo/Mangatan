part of 'google_drive_sync_storage.dart';

/// A session's compressed immutable packets, keyed by Drive file ID and
/// version. Never stores OAuth tokens or an HTTP client. Every sync still
/// fetches the listing and validates the metadata against each packet.
class ChimahonDrivePacketCache {
  ChimahonDrivePacketCache({this.maxBytes = 16 << 20});

  final int maxBytes;
  String? _scope;
  final _files = <String, Uint8List>{};
  int _bytes = 0;

  void clear() {
    _scope = null;
    _files.clear();
    _bytes = 0;
  }

  void _select(String scope, List<_DriveFile> listing) {
    if (_scope != scope) clear();
    _scope = scope;
    final visible = listing.map((file) => file.revision).toSet();
    _files.removeWhere((revision, bytes) {
      if (visible.contains(revision)) return false;
      _bytes -= bytes.length;
      return true;
    });
  }

  void _remember(String scope, String revision, Uint8List bytes) {
    if (_scope != scope ||
        _files.containsKey(revision) ||
        _files.length >= 256 ||
        bytes.length > maxBytes - _bytes) {
      return;
    }
    _files[revision] = bytes;
    _bytes += bytes.length;
  }
}

/// Bridges Chimahon's immutable Drive packets to the existing merge engine.
///
/// We project all visible packets, including our own, because the projection
/// has no persistent database of applied operations. The listing revision is
/// checked again before appending, including when the proposed delta is empty.
class ChimahonDriveSyncStorage extends GoogleDriveSyncStorage {
  ChimahonDriveSyncStorage({
    required super.accessToken,
    required super.deviceId,
    super.remoteFileName,
    super.client,
  });

  static const _mime = 'application/gzip';
  static const _codec = ChimahonSyncCodec();
  static const _host = GoogleDriveSyncStorage._apiHost;

  _LegacyDriveStorage? _legacy;
  ({String revision, ChimahonDrivePackets packets})? _observed;
  int _ownSeq = 0;
  ChimahonDrivePacketCache? _cache;
  String? _scope;

  /// Attach only after authenticating and resolving the stable account ID.
  void usePacketCache(ChimahonDrivePacketCache cache, {required String scope}) {
    if (scope.trim().isEmpty) {
      throw ArgumentError('Missing Drive account scope');
    }
    _cache = cache;
    _scope = scope;
  }

  // Match DriveSyncEngine's prefix and migration suffix after pagination.
  // Neither EPUB files nor legacy backups participate in a packet revision.
  Future<List<_DriveFile>> _discover() async {
    final files = await _listFiles(
      query: 'trashed = false',
      include: (name) =>
          name.startsWith('v2_') ||
          name == remoteFileName ||
          name.toLowerCase().endsWith('_sync.proto.gz'),
    );
    final packets = files.where((file) => file.name.startsWith('v2_')).toList();
    if (packets.isNotEmpty || files.isEmpty) return packets;
    // Chimahon migrates the newest legacy filename. Retain duplicate handling
    // for every copy of that name in case different clients wrote concurrently.
    return files.where((file) => file.name == files.first.name).toList();
  }

  @override
  Future<RemoteSyncSnapshot?> download() async {
    _observed = null;
    _legacy = null;
    final files = await _discover();
    _cache?._select(_scope!, files);
    if (files.isEmpty) return null;
    if (!files.first.name.startsWith('v2_')) {
      final legacy = _LegacyDriveStorage(this, files.first.name);
      final snapshot = await legacy._downloadLegacy(files);
      _legacy = legacy;
      return snapshot;
    }

    // Preserve Drive's ascending modification order as a stable tiebreaker.
    // Limit simultaneous requests even on a long uncompacted log.
    final unique = <(String, int), DriveDeltaPacket>{};
    for (final batch in files.reversed.toList().slices(4)) {
      final decoded = await Future.wait(batch.map(_downloadPacket));
      for (final packet in decoded) {
        final seq = packet.seq.toInt();
        if (packet.deviceId == deviceId && seq > _ownSeq) _ownSeq = seq;
        final key = (packet.deviceId, seq);
        final previous = unique[key];
        if (previous != null && !sameMessageBytes(previous, packet)) {
          throw const SyncStorageException(
            'Different Chimahon packets share the same device and sequence',
          );
        }
        unique[key] = packet;
      }
    }
    final ordered = unique.values.toList();
    mergeSort(
      ordered,
      compare: (first, second) {
        if (first.isSnapshot != second.isSnapshot) {
          return first.isSnapshot ? -1 : 1;
        }
        final time = first.createdAt.compareTo(second.createdAt);
        return time != 0 ? time : first.seq.compareTo(second.seq);
      },
    );
    final packets = ChimahonDrivePackets();
    for (final packet in ordered) {
      packets.add(packet);
    }
    final bytes = _codec.encode(packets.toBackup(), format: wireFormat);
    final revision = _packetRevision(files);
    _observed = (revision: revision, packets: packets);
    return RemoteSyncSnapshot(
      bytes: bytes,
      revision: revision,
      isCompleteRecovery: false,
      uploadRetainsAllRemoteByteBlobs: true,
      supportsAuthoritativeDownload: false,
    );
  }

  Future<DriveDeltaPacket> _downloadPacket(_DriveFile file) async {
    final cache = _cache;
    final scope = _scope;
    final cached = cache?._scope == scope ? cache?._files[file.revision] : null;
    var bytes = cached;
    if (bytes == null) {
      final response = await _client.get(
        Uri.https(_host, '/drive/v3/files/${file.id}', {'alt': 'media'}),
        headers: {..._authorizationHeaders, 'Accept': '*/*'},
      );
      if (_isConflictStatus(response.statusCode)) {
        throw const SyncConflictException();
      }
      _throwForResponse(response, 'download a Chimahon Drive packet');
      bytes = response.bodyBytes;
    }
    late final DriveDeltaPacket packet;
    try {
      packet = ChimahonDrivePackets.decode(bytes);
    } on ChimahonSyncFormatException {
      throw const SyncStorageException('Invalid Chimahon Drive packet');
    }
    // Drive can omit private appProperties. Supplied metadata must agree
    // with the validated packet, including Kotlin's default schema version.
    final expected = _properties(packet);
    if (file.name != _name(packet) ||
        expected.entries.any(
          (entry) =>
              file.appProperties.containsKey(entry.key) &&
              file.appProperties[entry.key] != entry.value,
        )) {
      throw const SyncStorageException(
        'Inconsistent or unsupported Chimahon Drive packet metadata',
      );
    }
    if (cached == null && scope != null) {
      cache?._remember(scope, file.revision, bytes);
    }
    return packet;
  }

  @override
  Future<String?> upload(
    Uint8List bytes, {
    String? expectedRevision,
    bool expectedAbsent = false,
  }) async {
    final legacy = _legacy;
    if (legacy != null) {
      if (expectedRevision == null || expectedAbsent) {
        throw const SyncConflictException();
      }
      return legacy.upload(bytes, expectedRevision: expectedRevision);
    }

    final next = _codec.decode(bytes).backup;
    final observed = _observed;
    if (expectedRevision != observed?.revision ||
        (expectedAbsent && expectedRevision != null)) {
      throw const SyncConflictException();
    }
    // Peers retain their highest applied sequence even after compaction removes
    // our files. Use an epoch-based sequence and advance beyond any visible one.
    final now = DateTime.now().toUtc();
    final micros = now.microsecondsSinceEpoch;
    if (_ownSeq == 0x7fffffffffffffff) {
      throw const SyncStorageException('Chimahon Drive sequence exhausted');
    }
    final seq = micros > _ownSeq ? micros : _ownSeq + 1;
    final packet = (observed?.packets ?? ChimahonDrivePackets()).changes(
      next,
      deviceId: deviceId,
      seq: seq,
      createdAt: now.millisecondsSinceEpoch,
      isSnapshot: observed == null,
    );

    final current = await _discover();
    if (observed == null
        ? current.isNotEmpty
        : _packetRevision(current) != observed.revision) {
      throw const SyncConflictException();
    }
    if (packet == null) return expectedRevision;

    _ownSeq = seq;
    final uploaded = await _appendPacket(packet);
    // A simultaneous append or compaction is safe for existing bytes but the
    // engine must re-merge before advancing its local baselines.
    final after = await _discover();
    if (!_sameDriveFileVersions(after, [...current, uploaded])) {
      throw const SyncConflictException();
    }
    _observed = null;
    return _packetRevision(after);
  }

  Future<_DriveFile> _appendPacket(DriveDeltaPacket packet) async {
    final name = _name(packet);
    final properties = _properties(packet);
    final response = await _sendMultipart(
      method: 'POST',
      uri: Uri.https(_host, '/upload/drive/v3/files', {
        'uploadType': 'multipart',
        'fields': 'id,name,modifiedTime,version,appProperties',
      }),
      metadata: {
        'name': name,
        'parents': ['appDataFolder'],
        'mimeType': _mime,
        'appProperties': properties,
      },
      bytes: ChimahonDrivePackets.encode(packet),
      contentType: _mime,
    );
    if (_isConflictStatus(response.statusCode)) {
      throw const SyncConflictException();
    }
    _throwForResponse(response, 'upload a Chimahon Drive packet');
    final uploaded = _DriveFile.fromJson(_decodeJsonObject(response.body));
    if (uploaded.id.isEmpty ||
        uploaded.version.isEmpty ||
        uploaded.name != name ||
        properties.entries.any(
          (e) => uploaded.appProperties[e.key] != e.value,
        )) {
      throw const SyncStorageException(
        'Google Drive did not confirm the Chimahon packet metadata',
      );
    }
    return uploaded;
  }

  static String _name(DriveDeltaPacket packet) =>
      'v2_${packet.isSnapshot ? 'snap' : 'delta'}_${packet.deviceId}_${packet.seq}.pb.gz';

  static Map<String, String> _properties(DriveDeltaPacket packet) => {
    'sv': packet.schemaVersion.toString(),
    'kind': packet.isSnapshot ? 'snap' : 'delta',
    'did': packet.deviceId,
    'seq': packet.seq.toString(),
    'ts': packet.createdAt.toString(),
  };

  static String _packetRevision(List<_DriveFile> files) {
    final revisions = files.map((file) => file.revision).toList()..sort();
    return 'v2:${crypto.sha256.convert(utf8.encode(jsonEncode(revisions)))}';
  }
}

/// Keeps the legacy ETag checks while also detecting another client's upgrade
/// to the packet protocol during any legacy preflight or post-write check.
class _LegacyDriveStorage extends GoogleDriveSyncStorage {
  _LegacyDriveStorage(this._owner, String name)
    : super(
        accessToken: _owner.accessToken,
        deviceId: _owner.deviceId,
        remoteFileName: name,
        client: _owner._client,
      );

  final ChimahonDriveSyncStorage _owner;

  @override
  Future<List<_DriveFile>> _listRemoteFiles() async {
    final files = await _owner._discover();
    if (files.any((file) => file.name != remoteFileName)) {
      throw const SyncConflictException();
    }
    return files;
  }
}
