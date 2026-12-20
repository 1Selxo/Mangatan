import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mangayomi/services/extension_server_installer.dart';
import 'package:path/path.dart' as path;

void main() {
  const asset = 'linux-x64-bundle.zip';
  const version = '1.0.10.1';
  final java = Platform.isWindows ? 'java.exe' : 'java';
  late Directory root;
  late int downloads;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('server-test-');
    downloads = 0;
  });
  tearDown(() async => root.delete(recursive: true));

  ExtensionServerInstaller server({
    bool corrupt = false,
    bool missingJava = false,
    bool wrongOrigin = false,
  }) {
    final zip = Archive()
      ..addFile(ArchiveFile.string('MExtensionServer-v$version-r1.jar', 'test'))
      ..addFile(ArchiveFile.string('../outside.txt', 'no'));
    if (!missingJava) {
      zip.addFile(ArchiveFile.string('jre/jre/bin/$java', 'jdk'));
    }
    final bytes = ZipEncoder().encode(zip);
    return ExtensionServerInstaller(
      MockClient((request) async {
        if (request.url.host == 'api.github.com') {
          final origin = wrongOrigin ? 'example.org' : 'github.com';
          final release = {
            'tag_name': 'v$version',
            'assets': [
              {
                'name': asset,
                'size': bytes.length,
                'digest': 'sha256:${sha256.convert(bytes)}',
                'browser_download_url':
                    'https://$origin/1Selxo/M-Extension-Server/releases/download/v$version/$asset',
              },
            ],
          };
          return http.Response(
            jsonEncode([
              {...release, 'draft': true, 'tag_name': 'v3.0'},
              {...release, 'prerelease': true, 'tag_name': 'v2.0'},
              release,
            ]),
            200,
          );
        }
        downloads++;
        return http.Response.bytes(
          corrupt ? List.filled(bytes.length, 0) : bytes,
          200,
        );
      }),
    );
  }

  test('first run and update prepare the latest stable runtime alongside existing files', () async {
    final installer = server();
    final prior = File(path.join(root.path, 'personal.txt'))
      ..writeAsStringSync('retain');
    final first = (await installer.prepare(
      root,
      asset: asset,
      installedVersion: '',
    ))!;
    expect(File(first.jrePath).existsSync(), isTrue);
    expect(File(first.jarPath).existsSync(), isTrue);
    expect(canAutoUpdateServer(root, first.jrePath, first.jarPath), isTrue);
    expect(File(path.join(root.path, 'outside.txt')).existsSync(), isFalse);
    final next = (await installer.prepare(
      root,
      asset: asset,
      installedVersion: '1.0.9.10',
    ))!;
    expect(next.jarPath, isNot(first.jarPath));
    expect(File(first.jarPath).existsSync(), isTrue);
    await ExtensionServerInstaller.discard(root, next.jarPath);
    expect(File(first.jarPath).existsSync(), isTrue);
    expect(File(next.jarPath).existsSync(), isFalse);
    await ExtensionServerInstaller.discard(root, prior.path);
    expect(prior.readAsStringSync(), 'retain');
    expect(downloads, 2);
  });
  test('current, newer and unsupported platforms do not download', () async {
    final installer = server();
    for (final current in [version, '1.0.11.0']) {
      expect(
        await installer.prepare(root, asset: asset, installedVersion: current),
        isNull,
      );
    }
    expect(
      await installer.prepare(
        root,
        asset: 'different.zip',
        installedVersion: '',
      ),
      isNull,
    );
    expect(
      canAutoUpdateServer(root, '/custom/java', '/custom/server.jar'),
      isFalse,
    );
    expect(downloads, 0);
  });
  test('broken downloads, wrong origins and incomplete runtimes leave no candidate', () async {
    for (final installer in [
      server(corrupt: true),
      server(missingJava: true),
      server(wrongOrigin: true),
    ]) {
      await expectLater(
        installer.prepare(root, asset: asset, installedVersion: ''),
        throwsFormatException,
      );
      expect(root.listSync(), isEmpty);
    }
    expect(downloads, 2);
  });
}
