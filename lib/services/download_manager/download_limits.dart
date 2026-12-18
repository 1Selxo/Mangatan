import 'dart:io';

import 'package:path/path.dart' as path;
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/services/reading_profiles.dart';

bool inDownloadWindow(int now, int from, int until) =>
    from == until ||
    (from < until ? now >= from && now < until : now >= from || now < until);

abstract final class DownloadLimits {
  static const prefs = ReadingProfile('downloads');
  static bool get scheduled => prefs.get('schedule', false);
  static int get limit => prefs.get('gib', 0);
  static bool get allowed {
    if (!scheduled) return true;
    final now = DateTime.now();
    return inDownloadWindow(
      now.hour * 60 + now.minute,
      prefs.get('from', 0),
      prefs.get('until', 360),
    );
  }

  static Future<int>? _pending;
  static Future<int> usage() =>
      _pending ??= _measure().whenComplete(() => _pending = null);
  static Future<int> _measure() async {
    final dir = await StorageProvider().getDirectory();
    if (dir == null) {
      throw const FileSystemException('Storage is not available');
    }
    final downloads = Directory(path.join(dir.path, 'downloads'));
    if (!await downloads.exists()) return 0;
    int bytes = 0;
    await for (final file in downloads.list(
      recursive: true,
      followLinks: false,
    )) {
      if (file is File) {
        try {
          bytes += await file.length();
        } on FileSystemException {
          if (await file.exists()) rethrow;
        }
      }
    }
    return bytes;
  }

  static Future<bool> atCapacity() async =>
      limit > 0 && await usage() >= limit * 1024 * 1024 * 1024;
}
