import 'dart:ffi';
import 'dart:io';

import 'package:mangayomi/utils/extensions/string_extensions.dart';
import 'package:path/path.dart' as path;

const extensionRuntimePrefix = 'mangatan-runtime-';
const extensionRuntimeOwnerMarker = '.mangatan-runtime';
const extensionRuntimePendingMarker = '.mangatan-pending';
const extensionServerFallbackVersion = '1.0.0';
const extensionServerJarPrefix = 'MExtensionServer-';
const extensionServerReleaseApiUrl =
    'https://api.github.com/repos/1Selxo/M-Extension-Server/releases?page=1&per_page=10';
const mExtensionServerReleaseUrl =
    'https://github.com/1Selxo/M-Extension-Server/releases/latest';

/// Distro-managed install locations for the extension server, newest layout
/// first. A Linux package (for example the `mangatan-extension-server` AUR
/// package) drops `MExtensionServer-<version>.jar` plus a `jre/jre/bin/java`
/// symlink to the system JRE here, so the bridge works without the user
/// pointing the file picker at anything.
///
/// These directories are owned by the package manager. Never extract into or
/// delete them; see [isManagedExtensionServerDirectory].
const extensionServerSystemDirectories = <String>[
  '/usr/share/mangatan/extension_server',
  '/usr/lib/mangatan/extension_server',
];

/// Whether [directory] is a package-managed location that the in-app installer
/// must not write to or wipe.
///
/// Matches an ancestor of a managed directory as well as the directory itself,
/// because the installer wipes its target with `delete(recursive: true)`. The
/// folder picker resolves the JAR recursively, so selecting `/usr/share/mangatan`
/// — or `/usr` — yields a working configuration whose next in-app update would
/// recursively delete everything beneath it. Subdirectories are covered too,
/// since they are equally package-owned.
bool isManagedExtensionServerDirectory(String directory) {
  if (directory.isEmpty) return false;
  // path.equals/isWithin canonicalize both sides, so a trailing separator or a
  // `..` segment cannot slip a package-owned path past this check.
  return extensionServerSystemDirectories.any(
    (managed) =>
        path.equals(managed, directory) ||
        path.isWithin(directory, managed) ||
        path.isWithin(managed, directory),
  );
}

/// Finds a package-managed extension server install, or null when none is
/// usable. Linux-only: no other platform ships a distro package.
///
/// A candidate only counts when it provides *both* a `java` executable and a
/// `MExtensionServer-*.jar`, so a partially removed package is skipped rather
/// than persisted as a broken configuration.
///
/// [directories] exists so tests can point at a temporary tree instead of the
/// real `/usr` paths; production callers use the default.
Future<SystemExtensionServerPaths?> findSystemExtensionServer({
  List<String> directories = extensionServerSystemDirectories,
}) async {
  if (!Platform.isLinux) return null;
  for (final candidate in directories) {
    final root = Directory(candidate);
    if (!await root.exists()) continue;
    // Reuses the same resolution the folder picker performs. Note the packaged
    // `java` must sit at `<root>/jre/jre/bin/java`: that preferred path is
    // probed with File.exists(), which follows symlinks, whereas the recursive
    // fallback lists with followLinks: false and would skip a symlink.
    final jrePath = await findExtensionServerJavaExecutable(root);
    if (jrePath == null) continue;
    final jarPath = await findExtensionServerJar(root);
    if (jarPath == null) continue;
    return SystemExtensionServerPaths(jrePath: jrePath, jarPath: jarPath);
  }
  return null;
}

/// A resolved pair of paths from an extension server install.
class SystemExtensionServerPaths {
  final String jrePath;
  final String jarPath;

  const SystemExtensionServerPaths({
    required this.jrePath,
    required this.jarPath,
  });
}

String? extensionServerDirectoryFromPaths({
  required String jrePath,
  required String extensionServerPath,
}) {
  if (extensionServerPath.isNotEmpty) {
    return path.dirname(extensionServerPath);
  }
  if (jrePath.isNotEmpty) {
    return path.dirname(jrePath);
  }
  return null;
}

/// The installer can be extracting a sibling while Settings is open. Keep
/// the configured pair together when detecting files in its parent folder.
Future<SystemExtensionServerPaths?> findExistingExtensionServer(
  Directory root, {
  required String java,
  required String jar,
}) async {
  if (path.isWithin(root.path, java) &&
      path.isWithin(root.path, jar) &&
      await File(java).exists() &&
      await File(jar).exists()) {
    return SystemExtensionServerPaths(jrePath: java, jarPath: jar);
  }

  // A directly selected runtime needs the same check as a nested one.
  if (await _isUnfinishedRuntime(root)) return null;
  final jrePath = await findExtensionServerJavaExecutable(root);
  if (jrePath == null) return null;
  final jarPath = await findExtensionServerJar(root);
  if (jarPath == null) return null;
  return SystemExtensionServerPaths(jrePath: jrePath, jarPath: jarPath);
}

Future<bool> _isUnfinishedRuntime(Directory dir) async {
  if (!path.basename(dir.path).startsWith(extensionRuntimePrefix)) return false;
  return !await File(path.join(dir.path, extensionRuntimeOwnerMarker))
          .exists() ||
      await File(path.join(dir.path, extensionRuntimePendingMarker)).exists();
}

// The installer inspects its own root before publishing it. Only filter
// descendants so it can still discover files in the freshly extracted ZIP.
Future<bool> _insideUnfinishedRuntime(Directory root, File file) async {
  for (
    var dir = file.parent;
    path.isWithin(root.path, dir.path);
    dir = dir.parent
  ) {
    if (await _isUnfinishedRuntime(dir)) return true;
  }
  return false;
}

Future<String?> findExtensionServerJavaExecutable(Directory root) async {
  final executableName = Platform.isWindows ? 'java.exe' : 'java';
  final preferredPath = path.join(
    root.path,
    'jre',
    'jre',
    'bin',
    executableName,
  );
  if (await File(preferredPath).exists()) {
    return preferredPath;
  }
  final direct = path.join(root.path, 'jre', 'bin', executableName);
  if (await File(direct).exists()) return direct;
  await for (final entity in root.list(recursive: true, followLinks: false)) {
    if (entity is File &&
        path.basename(entity.path).toLowerCase() == executableName &&
        !await _insideUnfinishedRuntime(root, entity)) {
      return entity.path;
    }
  }
  return null;
}

Future<String?> findExtensionServerJar(Directory root) async {
  // The packaged JAR sits next to the JRE. Avoid walking hundreds of JVM
  // files (and choosing a stale nested JAR) when the directory is explicit.
  await for (final entity in root.list(followLinks: false)) {
    final name = path.basename(entity.path);
    if (entity is File &&
        name.startsWith(extensionServerJarPrefix) &&
        name.endsWith('.jar')) {
      return entity.path;
    }
  }
  await for (final entity in root.list(recursive: true, followLinks: false)) {
    final fileName = path.basename(entity.path);
    if (entity is File &&
        fileName.startsWith(extensionServerJarPrefix) &&
        fileName.endsWith('.jar') &&
        !await _insideUnfinishedRuntime(root, entity)) {
      return entity.path;
    }
  }
  return null;
}

String? extensionServerAssetNameForCurrentPlatform() {
  final abi = Abi.current();
  if (Platform.isIOS) {
    return abi == Abi.iosArm64 ? 'macOS-arm64-bundle.zip' : null;
  }
  if (Platform.isWindows) {
    return abi == Abi.windowsX64 ? 'windows-x64-bundle.zip' : null;
  }
  if (Platform.isLinux) {
    return abi == Abi.linuxX64 ? 'linux-x64-bundle.zip' : null;
  }
  if (Platform.isMacOS) {
    return switch (abi) {
      Abi.macosArm64 => 'macOS-arm64-bundle.zip',
      Abi.macosX64 => 'macOS-x64-bundle.zip',
      _ => null,
    };
  }
  return null;
}

String resolveInstalledExtensionServerVersion(String extensionServerPath) {
  if (extensionServerPath.isEmpty) return '';
  return extractExtensionServerVersion(path.basename(extensionServerPath)) ??
      extensionServerFallbackVersion;
}

String resolveExtensionServerReleaseVersion(Map<String, dynamic> release) {
  final versionSource =
      release['tag_name']?.toString() ??
      release['name']?.toString() ??
      extensionServerFallbackVersion;
  return extractExtensionServerVersion(versionSource) ??
      versionSource.substringAfter('v').substringBefore('-');
}

String? extractExtensionServerVersion(String value) {
  final match = RegExp(r'v?(\d+(?:\.\d+)+)').firstMatch(value);
  return match?.group(1);
}
