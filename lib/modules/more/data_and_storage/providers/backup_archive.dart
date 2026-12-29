import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;

/// Assemble the JSON inside the archive. The chosen destination may be a
/// shared folder, so no uncompressed copy of the library should appear there.
Future<String> writeNativeBackupArchive({
  required Map<String, dynamic> sections,
  required String directory,
  required String name,
  required int compressionLevel,
  String? password,
}) => Isolate.run(() async {
  final path = p.join(directory, '$name.backup');
  final partial = File('$path.part');
  final entry = ArchiveFile.string('$name.backup.db', jsonEncode(sections));
  final encoder = ZipFileEncoder(password: password);
  try {
    encoder.create(partial.path, level: compressionLevel);
    try {
      encoder.addArchiveFile(entry);
    } finally {
      await encoder.close();
    }
    await partial.rename(path);
    return path;
  } catch (_) {
    if (await partial.exists()) await partial.delete();
    rethrow;
  }
});
