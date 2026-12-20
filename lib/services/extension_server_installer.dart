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
    final staging = await root.createTemp('mangatan-runtime-');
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
      await File(path.join(staging.path, '.mangatan-runtime'))
          .writeAsString(path.basename(jar));
      return SystemExtensionServerPaths(jrePath: java, jarPath: jar);
    } catch (_) {
      await staging.delete(recursive: true);
      rethrow;
    }
  }

  /// Only clean directories this installer created, never a legacy installation
  /// folder, which may contain unrelated user data.
  static Future<void> discard(Directory root, String jar) async {
    if (jar.isEmpty || isManagedExtensionServerDirectory(root.path)) return;
    final dir = File(jar).parent;
    if (!path.equals(dir.parent.path, root.path) ||
        !path.basename(dir.path).startsWith('mangatan-runtime-')) {
      return;
    }
    final marker = File(path.join(dir.path, '.mangatan-runtime'));
    try {
      if (await marker.exists() &&
          await marker.readAsString() == path.basename(jar)) {
        await dir.delete(recursive: true);
      }
    } on FileSystemException {
      // Windows may still be releasing the old Java process.
    }
  }
}
