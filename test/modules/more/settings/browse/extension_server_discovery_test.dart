import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:mangayomi/services/extension_server_installer.dart';
import 'package:mangayomi/modules/more/settings/browse/extension_server/extension_server_utils.dart';
import 'package:mangayomi/services/m_extension_server.dart';
import 'package:path/path.dart' as path;

/// Builds the layout a distro package installs: the JAR at the root plus a
/// `java` symlink at `jre/jre/bin/java`, the only place the app looks first.
Future<Directory> _writeManagedInstall(
  Directory parent, {
  String jarName = 'MExtensionServer-v1.0.6.0.jar',
  bool withJava = true,
  bool withJar = true,
}) async {
  final root = Directory(path.join(parent.path, 'extension_server'));
  await root.create(recursive: true);
  if (withJar) {
    await File(path.join(root.path, jarName)).writeAsString('jar');
  }
  if (withJava) {
    final bin = Directory(path.join(root.path, 'jre', 'jre', 'bin'));
    await bin.create(recursive: true);
    // Mirror the package exactly: a symlink to a system JRE, not a real file.
    // File.exists() follows links, so the preferred-path probe finds it; the
    // recursive fallback uses followLinks: false and would not.
    final target = File(path.join(parent.path, 'system-java'));
    await target.writeAsString('#!/bin/sh\n');
    await Link(path.join(bin.path, 'java')).create(target.path);
  }
  return root;
}

void main() {
  group('package-managed extension server discovery', () {
    late Directory temp;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('managed-server-');
    });

    tearDown(() async {
      if (await temp.exists()) await temp.delete(recursive: true);
    });

    test(
      'resolves a JAR and a symlinked java from a packaged layout',
      () async {
        final root = await _writeManagedInstall(temp);

        final resolved = await findSystemExtensionServer(
          directories: [root.path],
        );

        expect(resolved, isNotNull);
        expect(
          resolved!.jrePath,
          path.join(root.path, 'jre', 'jre', 'bin', 'java'),
          reason: 'the packaged java lives at the preferred path, as a symlink',
        );
        expect(
          resolved.jarPath,
          path.join(root.path, 'MExtensionServer-v1.0.6.0.jar'),
        );
        final selected = await findExistingExtensionServer(
          root,
          java: '',
          jar: '',
        );
        expect(selected?.jrePath, resolved.jrePath);
        expect(selected?.jarPath, resolved.jarPath);
      },
      skip: !Platform.isLinux,
    );

    test(
      'selects the top-level desktop JAR and direct jlink runtime together',
      () async {
        final root = await temp.createTemp('拡張 サーバー ');
        final javaName = Platform.isWindows ? 'java.exe' : 'java';
        final nested = Directory(path.join(root.path, 'backup'));
        await nested.create();
        await File(path.join(nested.path, javaName)).create();
        await File(path.join(nested.path, 'MExtensionServer-old.jar')).create();
        final jar = await File(
          path.join(root.path, 'MExtensionServer-review.jar'),
        ).create();
        final java = await File(path.join(root.path, 'jre', 'bin', javaName))
            .create(recursive: true);
        final resolved = await findExistingExtensionServer(
          root,
          java: '',
          jar: '',
        );
        expect(resolved?.jarPath, jar.path);
        expect(resolved?.jrePath, java.path);
      },
    );

    test('reports the packaged version rather than the fallback', () async {
      final root = await _writeManagedInstall(temp);
      final resolved = await findSystemExtensionServer(
        directories: [root.path],
      );

      expect(
        resolveInstalledExtensionServerVersion(resolved!.jarPath),
        '1.0.6.0',
        reason: 'a basename without a parseable version offers a bogus update',
      );
    }, skip: !Platform.isLinux);

    test(
      'skips a partially removed package instead of half-adopting it',
      () async {
        final noJar = await _writeManagedInstall(temp, withJar: false);
        expect(
          await findSystemExtensionServer(directories: [noJar.path]),
          isNull,
        );

        final other = await Directory.systemTemp.createTemp('managed-nojre-');
        addTearDown(() async {
          if (await other.exists()) await other.delete(recursive: true);
        });
        final noJava = await _writeManagedInstall(other, withJava: false);
        expect(
          await findSystemExtensionServer(directories: [noJava.path]),
          isNull,
        );
      },
      skip: !Platform.isLinux,
    );

    test('falls through to a later candidate directory', () async {
      final root = await _writeManagedInstall(temp);

      final resolved = await findSystemExtensionServer(
        directories: [path.join(temp.path, 'absent'), root.path],
      );

      expect(resolved, isNotNull);
      expect(resolved!.jarPath, contains('MExtensionServer-'));
    }, skip: !Platform.isLinux);

    test('returns null when nothing is installed', () async {
      expect(
        await findSystemExtensionServer(
          directories: [path.join(temp.path, 'absent')],
        ),
        isNull,
      );
    }, skip: !Platform.isLinux);
  });

  test(
    'folder detection still finds nested custom files without markers',
    () async {
      final root = await Directory.systemTemp.createTemp('custom-server-');
      addTearDown(() => root.delete(recursive: true));
      final java = await File(
        path.join(
          root.path,
          'tools',
          'bin',
          Platform.isWindows ? 'java.exe' : 'java',
        ),
      ).create(recursive: true);
      final jar = await File(
        path.join(root.path, 'lib', 'MExtensionServer-v1.5.jar'),
      ).create(recursive: true);

      final selected = await findExistingExtensionServer(
        root,
        java: '',
        jar: '',
      );
      expect(selected?.jrePath, java.path);
      expect(selected?.jarPath, jar.path);
    },
  );

  group('managed directory guard', () {
    test('recognises the documented system locations', () {
      for (final directory in extensionServerSystemDirectories) {
        expect(isManagedExtensionServerDirectory(directory), isTrue);
        expect(
          isManagedExtensionServerDirectory('$directory/'),
          isTrue,
          reason: 'a trailing separator must not defeat the wipe guard',
        );
        expect(
          isManagedExtensionServerDirectory('$directory/../extension_server'),
          isTrue,
          reason: 'the path is normalized before comparison',
        );
      }
    });

    test('leaves user-chosen directories writable', () {
      expect(isManagedExtensionServerDirectory(''), isFalse);
      expect(
        isManagedExtensionServerDirectory(
          '/home/user/Mangatan/extension_server',
        ),
        isFalse,
      );
      expect(
        isManagedExtensionServerDirectory('/usr/share/fonts'),
        isFalse,
        reason: 'an unrelated /usr path is not the installer\'s business',
      );
    });

    test('guards an ancestor of a managed directory', () {
      // The folder picker resolves the JAR recursively, so an ancestor is a
      // working selection — and the install would then delete(recursive: true)
      // the whole subtree, taking the package-owned files with it.
      for (final ancestor in [
        '/usr/share/mangatan',
        '/usr/share',
        '/usr',
        '/',
      ]) {
        expect(
          isManagedExtensionServerDirectory(ancestor),
          isTrue,
          reason: 'wiping $ancestor would destroy a package-managed install',
        );
      }
    });

    test('guards a subdirectory of a managed directory', () {
      expect(
        isManagedExtensionServerDirectory(
          '/usr/share/mangatan/extension_server/jre',
        ),
        isTrue,
        reason: 'everything under the server directory is package-owned too',
      );
    });

    test(
      'the installer refuses to write to a package-managed directory',
      () async {
        final installer = ExtensionServerInstaller(
          MockClient((_) async => throw StateError('unexpected download')),
        );
        for (final directory in extensionServerSystemDirectories) {
          expect(canAutoUpdateServer(Directory(directory), '', ''), isFalse);
          await expectLater(
            installer.prepare(
              Directory(directory),
              asset: 'linux-x64-bundle.zip',
              installedVersion: '',
            ),
            throwsA(isA<FileSystemException>()),
          );
        }
        final screen = File(
          'lib/modules/more/settings/browse/extension_server_screen.dart',
        ).readAsStringSync();
        expect(screen, contains('_resolveDownloadDirectory(l10n)'));
        expect(screen, isNot(contains('delete(recursive: true)')));
      },
    );
  });

  group('JRE version pre-flight', () {
    test('parses the runtime the Arch package depends on', () {
      // Verbatim from `java -version` under Arch jre21-openjdk 21.0.12.u8-1.
      expect(
        parseJreMajorVersion(
          'openjdk version "21.0.12" 2026-07-21\n'
          'OpenJDK Runtime Environment (build 21.0.12+8)\n'
          'OpenJDK 64-Bit Server VM (build 21.0.12+8, mixed mode, sharing)',
        ),
        21,
      );
    });

    test('reads the actual JRE version from a bundled release file', () {
      expect(
        parseJreMajorVersion(
          'IMPLEMENTOR_VERSION="99"\nJAVA_VERSION="21.0.13.1"\n',
        ),
        21,
      );
      expect(parseJreMajorVersion('JAVA_VERSION="1.8.0_452"'), 8);
      expect(parseJreMajorVersion('OS_VERSION="10.0"'), isNull);
    });

    test('parses a too-old runtime so the launch can be refused', () {
      expect(
        parseJreMajorVersion(
          'openjdk version "17.0.19" 2026-07-15\n'
          'OpenJDK Runtime Environment Temurin-17.0.19+7 (build 17.0.19+7)',
        ),
        17,
      );
      // The legacy scheme puts the feature version second: 1.8 means Java 8.
      expect(parseJreMajorVersion('java version "1.8.0_452"'), 8);
    });

    test('returns null on unparseable output so a probe never blocks', () {
      expect(parseJreMajorVersion(''), isNull);
      expect(parseJreMajorVersion('command not found'), isNull);
    });

    test('the service refuses to launch an unsupported runtime', () {
      final serviceSource = File('lib/services/m_extension_server.dart')
          .readAsStringSync()
          .replaceAll('\r\n', '\n');

      expect(
        serviceSource,
        contains('static const _minimumJreMajorVersion = 21;'),
        reason: 'the server JAR entry point is Java 21 bytecode',
      );
      expect(
        serviceSource,
        contains('final incompatibility = await _describeJreIncompatibility('),
        reason:
            'the plugin discards the JVM stderr, so the mismatch must be '
            'detected before launching rather than surfacing as a timeout',
      );
      expect(
        serviceSource,
        contains('final system = await findSystemExtensionServer();'),
        reason: 'an unconfigured desktop must adopt a distro install',
      );
      expect(
        serviceSource,
        contains('_persistResolvedServerPaths(java, jar);'),
        reason: 'the Settings screen must reflect the adopted paths',
      );
    });
  });

  group('Arch packaging contract', () {
    String read(String relativePath) =>
        File(relativePath).readAsStringSync().replaceAll('\r\n', '\n');

    test('the app package pulls in the startup dependency', () {
      final template = read('packaging/arch/PKGBUILD.template');

      expect(
        template,
        contains("'xdg-user-dirs'"),
        reason:
            'path_provider_linux shells out to the xdg-user-dir binary for the '
            'documents directory, and throws when it is absent — which also '
            'breaks the database directory, not just the extension server',
      );
      expect(
        template,
        contains('mangatan-extension-server: '),
        reason: 'the bridge must be discoverable but stay optional',
      );
    });

    test('the server package installs the layout the app probes', () {
      final template = read(
        'packaging/arch/PKGBUILD-extension-server.template',
      );

      expect(
        template,
        contains(r'_jar="MExtensionServer-v${pkgver}.jar"'),
        reason:
            'detection requires the MExtensionServer- prefix, a .jar suffix, '
            'and a parseable version in the basename',
      );
      expect(
        template,
        contains(r'"${pkgdir}/${_serverdir}/jre/jre/bin/java"'),
        reason: 'findExtensionServerJavaExecutable only probes this path first',
      );
      expect(
        template,
        contains("depends=('jre21-openjdk')"),
        reason:
            'java-runtime>=21 can be satisfied by a newer JVM installed at a '
            'different prefix, which would dangle the symlink above',
      );
      expect(
        template,
        contains(r'noextract=("${_bundle}")'),
        reason: 'the vendored JRE in the bundle must never reach the package',
      );
    });

    test('the server package extracts exactly one JAR', () {
      final template = read(
        'packaging/arch/PKGBUILD-extension-server.template',
      );

      // `bsdtar --extract` exits 0 when a pattern matches two entries and
      // concatenates them into one corrupt file, so the size floor below it
      // cannot catch that case — the match count has to be checked up front.
      expect(
        template,
        contains(
          r"""matches=$(bsdtar --list --file "${_bundle}" 'MExtensionServer-*.jar' | wc -l)""",
        ),
        reason: 'a second matching entry would silently corrupt the JAR',
      );
      expect(
        template,
        contains('if (( matches != 1 )); then'),
        reason: 'both zero and two matches must fail the build',
      );
      expect(
        template.indexOf('matches=\$(bsdtar --list'),
        lessThan(template.indexOf('bsdtar --extract')),
        reason: 'the count must gate the extraction, not follow it',
      );
    });
  });
}
