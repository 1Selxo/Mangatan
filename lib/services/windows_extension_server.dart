import 'dart:io';

import 'package:path/path.dart' as path;

/// Keep fresh managed installs off redirected or cloud-synced Documents.
/// Existing installations stay where they are, including staged updates.
String? windowsLocalRuntimeRoot(String? localAppData) {
  if (localAppData == null ||
      !path.windows.isAbsolute(localAppData) ||
      localAppData.startsWith(r'\\') ||
      localAppData.codeUnits.any((unit) => unit > 127)) {
    return null;
  }
  return path.windows.join(localAppData, 'Mangatan', 'extension_server');
}

Future<Process> startWindowsExtensionServer({
  required String java,
  required String jar,
  required int port,
}) {
  // The plugin uses CreateProcessA. Dart uses Unicode process APIs, but
  // Java can still convert its argv to the system code page. The working
  // directory can contain Japanese characters even on an English system.
  return Process.start(
    java,
    ['-jar', path.windows.basename(jar), '$port'],
    workingDirectory: path.windows.dirname(jar),
    runInShell: false,
  );
}
