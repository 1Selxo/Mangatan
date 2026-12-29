import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mangayomi/modules/more/settings/browse/extension_server/extension_server_utils.dart';
import 'package:mangayomi/services/extension_server_installer.dart';
import 'package:path/path.dart' as path;

void main() {
  const asset = 'linux-x64-bundle.zip';
  const latest = '1.0.10.1';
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
    String version = latest,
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

  test('only a complete, newer staged runtime can be claimed once', () async {
    final current = (await server(version: '1.0.9.0')
        .prepare(root, asset: asset, installedVersion: ''))!;
    final next = (await server().prepare(
      root,
      asset: asset,
      installedVersion: '1.0.9.0',
      stageForNextLaunch: true,
    ))!;
    Future<SystemExtensionServerPaths?> take(String platform, String jre) =>
        ExtensionServerInstaller.takeStagedUpdate(
          root,
          asset: platform,
          java: jre,
          jar: current.jarPath,
        );
    expect(await take('different.zip', current.jrePath), isNull);
    expect(await take(asset, '/custom/java'), isNull);
    final claimed = await take(asset, current.jrePath);
    expect(claimed?.jrePath, next.jrePath);
    expect(claimed?.jarPath, next.jarPath);
    expect(await take(asset, current.jrePath), isNull);
    // Rejecting a candidate after a failed handshake preserves the old pair.
    await ExtensionServerInstaller.discard(root, next.jarPath);
    expect(File(current.jrePath).existsSync(), isTrue);
    expect(File(current.jarPath).existsSync(), isTrue);
    expect(downloads, 2);
  });

  test(
    'an offline repair can reuse the current version if Java is gone',
    () async {
      final current = (await server().prepare(
        root,
        asset: asset,
        installedVersion: '',
      ))!;
      Future<SystemExtensionServerPaths?> claim() =>
          ExtensionServerInstaller.takeStagedUpdate(
            root,
            asset: asset,
            java: current.jrePath,
            jar: current.jarPath,
          );
      Future<SystemExtensionServerPaths?> stage() => server().prepare(
        root,
        asset: asset,
        installedVersion: '',
        stageForNextLaunch: true,
      );

      await stage();
      expect(await claim(), isNull);
      final replacement = (await stage())!;
      await File(current.jrePath).delete();
      expect((await claim())?.jarPath, replacement.jarPath);
      expect(await File(current.jarPath).exists(), isTrue);
      expect(downloads, 3);
    },
  );

  test('top-level JAR wins over an unrelated nested installation', () async {
    final nested = await root.createTemp('old');
    await File(path.join(nested.path, 'MExtensionServer-v1.0.jar')).create();
    final jar = await File(path.join(root.path, 'MExtensionServer-v2.0.jar'))
        .create();
    expect(await findExtensionServerJar(root), jar.path);
  });

  test('a corrupt marker cannot hide another staged update', () async {
    for (var index = 0; index < 2; index++) {
      await server().prepare(
        root,
        asset: asset,
        installedVersion: '1.0',
        stageForNextLaunch: true,
      );
    }
    // Directory iteration order differs across filesystems.
    final first = await root.list().first;
    await File(path.join(first.path, extensionRuntimePendingMarker))
        .writeAsBytes([0xff]);
    final update = await ExtensionServerInstaller.takeStagedUpdate(
      root,
      asset: asset,
      java: path.join(root.path, java),
      jar: path.join(root.path, 'MExtensionServer-1.0.jar'),
    );
    expect(update, isNotNull);
    expect(path.isWithin(first.path, update!.jarPath), isFalse);
    expect(path.isWithin(first.path, update.jrePath), isFalse);
  });

  test(
    'folder detection ignores staged and partly extracted siblings',
    () async {
      final staged = (await server().prepare(
        root,
        asset: asset,
        installedVersion: '1.0',
        stageForNextLaunch: true,
      ))!;
      final partial = await root.createTemp(extensionRuntimePrefix);
      await File(path.join(partial.path, java)).create();
      await File(path.join(partial.path, 'MExtensionServer-3.0.jar')).create();
      for (final dir in [root, File(staged.jarPath).parent, partial]) {
        expect(
          await findExistingExtensionServer(dir, java: '', jar: ''),
          isNull,
        );
      }

      final active = (await server(version: '1.0')
          .prepare(root, asset: asset, installedVersion: ''))!;
      final selected = await findExistingExtensionServer(
        root,
        java: active.jrePath,
        jar: active.jarPath,
      );
      expect(selected?.jrePath, active.jrePath);
      expect(selected?.jarPath, active.jarPath);
      final rediscovered = await findExistingExtensionServer(
        root,
        java: '',
        jar: '',
      );
      expect(rediscovered?.jrePath, active.jrePath);
      expect(rediscovered?.jarPath, active.jarPath);
      expect(File(staged.jarPath).existsSync(), isTrue);
    },
  );

  test(
    'manual updates cannot be rolled back by an older pending runtime',
    () async {
      final staged = (await server().prepare(
        root,
        asset: asset,
        installedVersion: '1.0.9.0',
        stageForNextLaunch: true,
      ))!;
      final current = (await server(version: '1.0.11.0')
          .prepare(root, asset: asset, installedVersion: '1.0.9.0'))!;
      expect(
        await ExtensionServerInstaller.takeStagedUpdate(
          root,
          asset: asset,
          java: current.jrePath,
          jar: current.jarPath,
        ),
        isNull,
      );
      expect(File(staged.jarPath).existsSync(), isFalse);
      expect(File(current.jarPath).existsSync(), isTrue);
    },
  );

  test('a staged Java symlink outside the bundle is never launched', () async {
    final staged = (await server().prepare(
      root,
      asset: asset,
      installedVersion: '1.0.9.0',
      stageForNextLaunch: true,
    ))!;
    final outside = File(path.join(root.path, 'custom-java'))
      ..writeAsStringSync('retain');
    await File(staged.jrePath).delete();
    await Link(staged.jrePath).create(outside.path);
    expect(
      await ExtensionServerInstaller.takeStagedUpdate(
        root,
        asset: asset,
        java: outside.path,
        jar: path.join(root.path, 'MExtensionServer-v1.0.9.0.jar'),
      ),
      isNull,
    );
    expect(outside.readAsStringSync(), 'retain');
  }, skip: Platform.isWindows);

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
    for (final current in [latest, '1.0.11.0']) {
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
