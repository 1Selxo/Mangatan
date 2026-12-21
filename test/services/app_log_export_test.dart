import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/services/app_log_export.dart';
import 'package:mangayomi/services/crash_report.dart';
import 'package:mangayomi/services/crash_route_observer.dart';
import 'package:mangayomi/utils/log/logger.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import '../perf/temp_path_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late File saved;
  final paths = PathProviderPlatform.instance;

  setUp(() {
    root = Directory.systemTemp.createTempSync('mangatan_logs');
    saved = File(p.join(root.path, 'logs.txt'));
    PathProviderPlatform.instance = TempPathProvider(root.path);
    PackageInfo.setMockInitialValues(
      appName: 'Mangatan',
      packageName: 'mangatan',
      version: '1.2.3',
      buildNumber: '45',
      buildSignature: '',
    );
  });

  tearDown(() async {
    await AppLogger.dispose();
    CrashReports.resetForTest();
    PathProviderPlatform.instance = paths;
    root.deleteSync(recursive: true);
  });

  test(
    'shares recent activity and saved errors without enabling file logging',
    () async {
      await CrashReports.init(root);
      for (var i = 0; i < 2; i++) {
        CrashReports.record(
          source: 'FlutterError',
          screen: '/reader',
          error: 'Reader failed',
          stack: StackTrace.fromString(
            '#0 Page.build (package:app/page.dart:7)',
          ),
        );
      }
      CrashReports.resetForTest();
      final ready = CrashReports.init(root);
      AppLogger.log('OCR failed', logLevel: LogLevel.warning);
      final file = await createAppLogExport();
      await ready;
      final text = await file.readAsString();
      expect(p.basename(file.path), 'Mangatan-logs.txt');
      expect(text, contains('Mangatan 1.2.3 (45)'));
      expect(text, contains('Device: '));
      expect(text, contains('[FlutterError][/reader][x2] Reader failed'));
      expect(text, contains('#0 Page.build'));
      expect(text, contains('[WARNING] OCR failed'));
      expect(saved.existsSync(), isFalse);
      expect(CrashReports.reports, hasLength(1));
    },
  );

  test(
    'never shares the live log or puts previously unsaved activity in it',
    () async {
      AppLogger.log('before opt-in');
      await AppLogger.startSaving(directory: root);
      AppLogger.log('before share');
      final file = await createAppLogExport();
      AppLogger.log('after share');
      await AppLogger.dispose();
      expect(file.path, isNot(saved.path));
      expect(file.readAsStringSync(), contains('before share'));
      expect(file.readAsStringSync(), isNot(contains('after share')));
      expect(saved.readAsStringSync(), isNot(contains('before opt-in')));
      expect(saved.readAsStringSync(), contains('after share'));
    },
  );

  test(
    'keeps the previous session tail when rotating an oversized log',
    () async {
      saved.writeAsStringSync('discarded ${"a" * 110000}\nlast error 前回\n');
      AppLogger.log('startup');
      await AppLogger.startSaving(directory: root, includeStartup: true);
      final file = await createAppLogExport();
      final text = file.readAsStringSync();
      expect(text, isNot(contains('discarded')));
      expect(text, contains('last error 前回'));
      expect(text, contains('startup'));
      expect(saved.lengthSync(), lessThan(102400));
    },
  );

  test('in-memory log stays bounded when saving is off', () {
    for (var i = 0; i < 201; i++) {
      AppLogger.log('event #$i');
    }
    final lines = AppLogger.snapshot().split('\n');
    expect(lines, hasLength(200));
    expect(lines.first, endsWith('event #1'));
    expect(lines.last, endsWith('event #200'));
  });

  test(
    'stopping disk writes keeps this session available for sharing',
    () async {
      await AppLogger.startSaving(directory: root);
      AppLogger.log('before stop');
      await AppLogger.stopSaving();
      AppLogger.log('after stop');
      final text = await (await createAppLogExport()).readAsString();
      expect(text, contains('before stop'));
      expect(text, contains('after stop'));
      expect(saved.readAsStringSync(), isNot(contains('after stop')));
    },
  );

  test('turning saving off while opening storage cancels the writer', () async {
    final starting = AppLogger.startSaving(directory: root);
    await AppLogger.stopSaving();
    await starting;
    AppLogger.log('off');
    await AppLogger.dispose();
    expect(saved.readAsStringSync(), isEmpty);
  });

  test('sharing still works when the saved log is inaccessible', () async {
    await Directory(saved.path).create();
    await AppLogger.startSaving(directory: root, includeStartup: true);
    AppLogger.log('recent activity');
    final text = await (await createAppLogExport()).readAsString();
    expect(text, contains('recent activity'));
    expect(text, contains('Could not save logs'));
  });

  test('captures screen names without route IDs or query parameters', () {
    final observer = CrashRouteObserver();
    for (final name in [
      '/reader/86324?title=private',
      '/about?token=private',
    ]) {
      observer.didPush(
        MaterialPageRoute<void>(
          settings: RouteSettings(name: name),
          builder: (_) => const SizedBox(),
        ),
        null,
      );
    }
    final text = AppLogger.snapshot();
    expect(text, contains('Screen /reader'));
    expect(text, contains('Screen /about'));
    expect(text, isNot(contains('86324')));
    expect(text, isNot(contains('private')));
  });

  test(
    'filters credentials, chapter names and terminal escapes in exports',
    () {
      final text = buildAppLogText(
        appVersion: '1.2.3 (45)',
        device: 'Windows',
        reports: [
          CrashReport(
            source: 'network',
            time: DateTime(2026),
            error: 'https://private:pass@source.test?key=private',
            stack: r'C:\Users\private name\AppData\app.dart',
          ),
        ],
        logs: '''
\x1b[34mINFO\x1b[0m bridge started
GET https://source.test/private?key=private
Authorization: Bearer private
Cookie: session=private; auth=private
{"access_token":"private"}
X-Api-Key: private
/home/private/logs
ChapterRecognition: no number detected in "private" (manga: "private")
''',
      );
      expect(text, isNot(contains('private')));
      expect(text, isNot(contains('\x1b')));
      expect(text, contains('INFO bridge started'));
      expect(text, contains('https://source.test/...'));
      expect(text, contains('ChapterRecognition: no number detected'));
    },
  );
}
