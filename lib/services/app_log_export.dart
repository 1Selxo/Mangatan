import 'dart:io';

import 'package:mangayomi/services/crash_report.dart';
import 'package:mangayomi/services/crash_report_issue.dart';
import 'package:mangayomi/utils/device_description.dart';
import 'package:mangayomi/utils/log/logger.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

/// Only called when the reader chooses Share logs. Keep a single export in
/// the app cache because desktop share targets can open it after we return.
Future<File> createAppLogExport() async {
  await CrashReports.ready;
  final text = buildAppLogText(
    appVersion: await appVersionDescription(),
    device: await deviceDescription(),
    reports: CrashReports.reports,
    logs: AppLogger.snapshot(),
  );
  final cache = await getApplicationCacheDirectory();
  final file = File(path.join(cache.path, 'Mangatan-logs.txt'));
  return file.writeAsString(text, flush: true);
}

String buildAppLogText({
  required String appVersion,
  required String device,
  required List<CrashReport> reports,
  required String logs,
}) {
  final out = StringBuffer()
    ..writeln('Mangatan $appVersion')
    ..writeln('Device: $device')
    ..writeln('Exported: ${DateTime.now().toIso8601String()} (local time)')
    ..writeln()
    ..writeln('Recent errors (newest first)');
  if (reports.isEmpty) out.writeln('No errors recorded.');
  for (final report in reports.reversed) {
    out.writeln(recentErrorsText([report]));
    if (report.stack case final stack?) out.writeln(stack);
    out.writeln();
  }
  out
    ..writeln()
    ..writeln('Recent app logs')
    ..writeln(logs.trim().isEmpty ? 'No messages recorded.' : logs.trimRight());

  // The bridge uses terminal colours. Old log files and native output can
  // include raw credentials and chapter names even when errors were filtered.
  return redact(
    out
        .toString()
        .replaceAll(RegExp(r'\x1b\[[0-9;]*m'), '')
        .replaceAll(
          RegExp(r'ChapterRecognition: no number detected in [^\r\n]*'),
          'ChapterRecognition: no number detected',
        ),
  );
}
