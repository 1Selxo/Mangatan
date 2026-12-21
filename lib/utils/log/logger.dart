import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/repositories/settings_repository.dart';
import 'package:path/path.dart' as path;

class AppLogger {
  static IOSink? _sink;
  static int _savingGeneration = 0;

  // Keep the latest messages available for an explicit share even when
  // saving logs across launches is off or storage is unavailable.
  static const _maxEntries = 200;
  static const _maxBytes = 100 * 1024;
  static final List<String> _recent = [];
  static String _previous = '';

  static Future<void> init() async {
    if ((await settingsRepository.currentAsync)?.enableLogs ?? false) {
      await startSaving(includeStartup: true);
    }
  }

  static Future<void> startSaving({
    Directory? directory,
    bool includeStartup = false,
  }) async {
    if (_sink != null) return;
    final generation = ++_savingGeneration;
    try {
      directory ??= await StorageProvider().getDefaultDirectory();
      if (directory == null) return;
      final file = File(path.join(directory.path, 'logs.txt'));
      await file.create(recursive: true);
      // The end of the last session can be the only trace of a crash.
      final size = await file.length();
      if (includeStartup || size > _maxBytes) {
        final tail = await _readTail(file, size);
        if (generation != _savingGeneration) return;
        if (includeStartup) _previous = tail;
        if (size > _maxBytes) await file.writeAsString(tail);
      }

      // The switch may already be off by the time storage is ready.
      if (generation != _savingGeneration) return;
      _sink = file.openWrite(mode: FileMode.append);

      // Switching saving on mid-session must not persist older activity.
      if (includeStartup) {
        for (final line in _recent) {
          _sink!.writeln(line);
        }
      }
      log('Logger initialized');
    } on IOException catch (error) {
      // A failure to open optional log storage must not abort app startup.
      log('Could not save logs: $error', logLevel: LogLevel.warning);
    }
  }

  static void log(String message, {LogLevel logLevel = LogLevel.info}) {
    final now = DateTime.now();
    final timestamp =
        '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year.toString().padLeft(4, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';

    final logMessage = '[$timestamp][${logLevel.toString()}] $message';
    if (_recent.length >= _maxEntries) _recent.removeAt(0);
    _recent.add(
      logMessage.length > 4096
          ? '${logMessage.substring(0, 4096)}…'
          : logMessage,
    );
    _sink?.writeln(logMessage);
  }

  // Reading from memory includes messages still buffered by IOSink. Flushing
  // the live sink would prevent other callbacks from logging during the share.
  static String snapshot() =>
      [if (_previous.isNotEmpty) _previous.trimRight(), ..._recent].join('\n');

  static Future<String> _readTail(File file, int size) async {
    final start = size > _maxBytes ? size - _maxBytes : 0;
    final text = await file
        .openRead(start, size)
        .transform(const Utf8Decoder(allowMalformed: true))
        .join();
    // Drop a partial first line, which can start in the middle of a secret.
    if (start == 0) return text;
    final newline = text.indexOf('\n');
    return newline < 0 ? '' : text.substring(newline + 1);
  }

  static Future<void> stopSaving() async {
    _savingGeneration++;
    final sink = _sink;
    _sink = null;
    _previous = '';
    await sink?.close();
  }

  static Future<void> dispose() async {
    _recent.clear();
    await stopSaving();
  }
}

enum LogLevel {
  debug,
  info,
  warning,
  error;

  @override
  String toString() {
    switch (this) {
      case LogLevel.debug:
        return 'DEBUG';
      case LogLevel.info:
        return 'INFO';
      case LogLevel.warning:
        return 'WARNING';
      case LogLevel.error:
        return 'ERROR';
    }
  }
}
