import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/modules/more/data_and_storage/providers/backup_archive.dart';
import 'package:mangayomi/modules/more/data_and_storage/providers/backup_decoder.dart';

void main() {
  late Directory directory;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('native-backup-');
  });
  tearDown(() => directory.delete(recursive: true));

  for (final encrypted in [false, true]) {
    test(
      'backup round-trip without a plaintext staging file, encrypted=$encrypted',
      () async {
        final sections = {
          'version': '2',
          'manga': [
            {'name': '先生と𠮷野'},
          ],
        };
        final password = encrypted ? 'round-trip-test' : null;
        final path = await writeNativeBackupArchive(
          sections: sections,
          directory: directory.path,
          name: 'mangatan_test',
          compressionLevel: 6,
          password: password,
        );
        expect(directory.listSync().map((f) => f.path), [path]);
        final archive = ZipDecoder().decodeBytes(
          await File(path).readAsBytes(),
          password: password,
        );
        expect(archive.files.single.name, 'mangatan_test.backup.db');
        expect(jsonDecode(utf8.decode(archive.files.single.content)), sections);
        expect(await readMangayomiBackupJson(path, password), sections);
      },
    );
  }

  test('legacy embedded passwords never enter the decoded settings', () async {
    final path = await writeNativeBackupArchive(
      sections: {
        'version': '2',
        'settings': [
          {'backupEncryptionEnabled': true},
        ],
        'backupEncryptionPassword': 'legacy-fixture',
      },
      directory: directory.path,
      name: 'mangatan_legacy',
      compressionLevel: 6,
    );
    final decoded = await readMangayomiBackupJson(path, null);
    expect(decoded.containsKey('backupEncryptionPassword'), isFalse);
  });

  test('publishing failure removes the unfinished archive', () async {
    final destination = await Directory(
      '${directory.path}/mangatan_test.backup',
    ).create();
    await expectLater(
      writeNativeBackupArchive(
        sections: {'version': '2', 'manga': []},
        directory: directory.path,
        name: 'mangatan_test',
        compressionLevel: 6,
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(directory.listSync().map((f) => f.path), [destination.path]);
  });
}
