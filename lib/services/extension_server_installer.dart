import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:http/http.dart' as http;
import 'package:mangayomi/modules/more/settings/browse/extension_server/extension_server_release.dart';
import 'package:mangayomi/modules/more/settings/browse/extension_server/extension_server_utils.dart';
import 'package:mangayomi/services/fetch_sources_list.dart'
    show compareVersions;
import 'package:path/path.dart' as path;

/// Only app installs are updated automatically. Custom JREs and distribution
/// packages remain the responsibility of their owner.
bool canAutoUpdateServer(Directory root, String java, String jar) {
  if (isManagedExtensionServerDirectory(root.path)) return false;
  if (java.isEmpty && jar.isEmpty) return true;
  return [
    java,
    jar,
  ].every((file) => file.isEmpty || path.isWithin(root.path, file));
}

/// Extracting the bundled JRE is CPU intensive. Keep it off the UI isolate.
Future<void> _extract(String zip, String destination) => Isolate.run(
  () => extractFileToDisk(zip, destination, maxSize: 1024 * 1024 * 1024),
);

/// A candidate lives alongside the working server until it has passed the
/// bridge handshake. Never clear a user-selected directory to install an update.
class ExtensionServerInstaller {
  ExtensionServerInstaller(this.client);
  final http.Client client;

  Future<SystemExtensionServerPaths?> prepare(
    Directory root, {
    required String asset,
    required String installedVersion,
    ExtensionServerRelease? release,
    bool stageForNextLaunch = false,
    void Function(int received, int total)? onProgress,
  }) async {
    if (isManagedExtensionServerDirectory(root.path)) {
      throw FileSystemException('Package-managed extension server', root.path);
    }
    final latest =
        release ?? await ExtensionServerRelease.latest(client, asset);
    if (latest == null ||
        (installedVersion.isNotEmpty &&
            compareVersions(installedVersion, latest.version) >= 0)) {
      return null;
    }
    await root.create(recursive: true);
    final staging = await root.createTemp(extensionRuntimePrefix);
    final zip = File(path.join(staging.path, 'bundle.zip'));
    try {
      await latest.download(client, zip, onProgress: onProgress);
      await _extract(zip.path, staging.path);
      await zip.delete();
      final java = await findExtensionServerJavaExecutable(staging);
      final jar = await findExtensionServerJar(staging);
      if (java == null ||
          jar == null ||
          resolveInstalledExtensionServerVersion(jar) != latest.version) {
        throw const FormatException(
          'Missing or mismatched extension server files.',
        );
      }
      if (!Platform.isWindows) {
        final mode = await Process.run('chmod', ['u+x', java]);
        if (mode.exitCode != 0) {
          throw FileSystemException('Could not make Java executable', java);
        }
      }
      // Write the owner marker last so folder detection never sees a staged
      // bundle as a finished installation while these writes are in progress.
      if (stageForNextLaunch) {
        await File(path.join(staging.path, extensionRuntimePendingMarker))
            .writeAsString(asset, flush: true);
      }
      await File(path.join(staging.path, extensionRuntimeOwnerMarker))
          .writeAsString(path.basename(jar));
      return SystemExtensionServerPaths(jrePath: java, jarPath: jar);
    } catch (_) {
      await staging.delete(recursive: true);
      rethrow;
    }
  }

  /// Claim an update from a previous session once. Only inspect our own
  /// immediate child directories, never a path read from the marker.
  static Future<SystemExtensionServerPaths?> takeStagedUpdate(
    Directory root, {
    required String asset,
    required String java,
    required String jar,
  }) async {
    if (!canAutoUpdateServer(root, java, jar)) return null;
    final currentVersion = resolveInstalledExtensionServerVersion(jar);
    try {
      await for (final dir in root.list(followLinks: false)) {
        if (dir is! Directory ||
            !path.basename(dir.path).startsWith(extensionRuntimePrefix) ||
            path.isWithin(dir.path, java) ||
            path.isWithin(dir.path, jar)) {
          continue;
        }
        try {
          final pending = File(
            path.join(dir.path, extensionRuntimePendingMarker),
          );
          if (!await pending.exists() ||
              await pending.readAsString() != asset) {
            continue;
          }
          final owner = File(path.join(dir.path, extensionRuntimeOwnerMarker));
          final candidateJar = await findExtensionServerJar(dir);
          if (candidateJar == null ||
              !await owner.exists() ||
              await owner.readAsString() != path.basename(candidateJar)) {
            continue;
          }
          final candidateJava = await findExtensionServerJavaExecutable(dir);
          final version = resolveInstalledExtensionServerVersion(candidateJar);
          final order = compareVersions(currentVersion, version);
          // A staged copy of the same version can repair a missing JRE or
          // JAR offline. Never replace a complete pair with a duplicate.
          final duplicate =
              order == 0 &&
              await File(java).exists() &&
              await File(jar).exists();
          await pending.delete();
          if (candidateJava == null ||
              !path.isWithin(
                await dir.resolveSymbolicLinks(),
                await File(candidateJava).resolveSymbolicLinks(),
              ) ||
              order > 0 ||
              duplicate) {
            await discard(root, candidateJar);
            continue;
          }
          return SystemExtensionServerPaths(
            jrePath: candidateJava,
            jarPath: candidateJar,
          );
        } on FileSystemException {
          // An unreadable sibling must not hide the next complete update.
        } on FormatException {
          // Ignore a corrupt marker and continue searching.
        }
      }
    } on FileSystemException {
      // An unavailable root must never block the working runtime.
    }
    return null;
  }

  /// Only clean directories this installer created, never a legacy installation
  /// folder, which may contain unrelated user data.
  static Future<void> discard(Directory root, String jar) async {
    if (jar.isEmpty || isManagedExtensionServerDirectory(root.path)) return;
    final dir = File(jar).parent;
    if (!path.equals(dir.parent.path, root.path) ||
        !path.basename(dir.path).startsWith(extensionRuntimePrefix)) {
      return;
    }
    final marker = File(path.join(dir.path, extensionRuntimeOwnerMarker));
    try {
      if (await marker.exists() &&
          await marker.readAsString() == path.basename(jar)) {
        await dir.delete(recursive: true);
      }
    } on FileSystemException {
      // Windows may still be releasing the old Java process.
    } on FormatException {
      // A damaged owner marker is not proof that this directory is ours.
    }
  }
}
