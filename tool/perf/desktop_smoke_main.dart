// Run the real application, Isar, desktop JVM and dictionary popup together.
// Build with --debug --dart-define=MANGATAN_PERF_HARNESS=true and a fresh
// MANGATAN_PERF_ROOT. The two absolute paths point to a local Java 21 runtime
// and an M-Extension-Server JAR. No account, sample library or remote source
// is required. See the Windows CI job for the invocation.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/widgets.dart';
import 'package:mangayomi/main.dart' as app;
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/modules/library/library_screen.dart';
import 'package:mangayomi/modules/mining/widgets/dictionary_lookup_popup.dart';
import 'package:mangayomi/services/hoshidicts/dictionary_storage.dart';
import 'package:mangayomi/services/hoshidicts/hoshidicts_backend.dart';
import 'package:mangayomi/services/hoshidicts/yomitan_kanji_dictionary.dart';
import 'package:mangayomi/services/mining/dictionary_update_service.dart';
import 'package:mangayomi/services/mining/mining_models.dart';
import 'package:mangayomi/services/perf/benchmark_data_root.dart';
import 'package:mangayomi/services/perf/startup_trace.dart';
import 'package:path/path.dart' as p;

final _clock = Stopwatch();
late final File _report;

void _log(String message) {
  _report.writeAsStringSync(
    '${_clock.elapsedMilliseconds} ms  $message\n',
    mode: FileMode.append,
    flush: true,
  );
}

void main() {
  if (!kBenchmarkHarness) exit(2);
  applyBenchmarkDataRoot();
  final root = Directory(Platform.environment[benchmarkDataRootVariable]!);
  if (!root.existsSync() || root.listSync().isNotEmpty) exit(2);
  _clock.start();
  _report = File(p.join(root.path, 'smoke.txt'));
  _log('Starting Mangatan');
  final java = Platform.environment['MANGATAN_SMOKE_JAVA']!;
  final jar = Platform.environment['MANGATAN_SMOKE_JAR']!;
  for (final file in [java, jar]) {
    if (!p.isAbsolute(file) || !File(file).existsSync()) {
      _log('Missing Java or server JAR');
      exit(2);
    }
  }
  Timer(const Duration(minutes: 3), () {
    _log('FAIL startup or smoke check timed out');
    exit(1);
  });
  var started = false;
  StartupTrace.addListener((mark) {
    _log(mark.phase);
    if (mark.phase == 'database') {
      // This runs immediately before runApp, ahead of the first-frame launch.
      final db = app.isar;
      db.writeTxnSync(() {
        db.settings.putSync(
          db.settings.getSync(227)!
            ..jrePath = java
            ..extensionServerPath = jar
            ..androidProxyServer = 'http://127.0.0.1:0'
            ..onboardingCompleted = true,
        );
      });
    }
    if (!started && mark.phase == 'first_frame') {
      started = true;
      unawaited(_check(root));
    }
  });
  app.main(const []);
}

Element? _library() {
  Element? found;
  void visit(Element element) {
    if (found != null) return;
    if (element.widget is LibraryScreen) {
      found = element;
    } else {
      element.visitChildren(visit);
    }
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
  return found;
}

Future<void> _until(bool Function() condition, String step) async {
  final elapsed = Stopwatch()..start();
  while (!condition()) {
    if (elapsed.elapsed > const Duration(seconds: 60)) {
      throw TimeoutException(step);
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  _log(step);
}

Future<void> _check(Directory root) async {
  try {
    await _until(() => _library() != null, 'Library opened');
    Uri? server;
    await _until(() {
      server = Uri.tryParse(
        app.isar.settings.getSync(227)!.androidProxyServer ?? '',
      );
      return server?.host == '127.0.0.1' && server!.hasPort && server!.port > 0;
    }, 'Local extension server ready');
    final client = HttpClient();
    try {
      final request = await client.getUrl(server!.resolve('/capabilities'));
      final response = await request.close().timeout(
        const Duration(seconds: 5),
      );
      final caps = jsonDecode(await utf8.decoder.bind(response).join());
      if (response.statusCode != 200 ||
          caps['mangatanMihonBridge'] != 1 ||
          caps['sourceFactory'] != true ||
          caps['preferenceCallbacks'] != true) {
        throw StateError('Unexpected extension server response');
      }
    } finally {
      client.close(force: true);
    }
    _log('Capabilities verified');
    await _until(
      () => StartupTrace.marks.any((m) => m.phase == 'post_launch_done'),
      'Desktop services initialized',
    );
    await _installFixture(root);
    await _lookup('先生', 'teacher');
    await _lookup('小学校', 'primary school');
    await WidgetsBinding.instance.handleRequestAppExit();
    _log('PASS');
    exit(0);
  } catch (error, stack) {
    _log('FAIL $error\n$stack');
    exit(1);
  }
}

Future<void> _installFixture(Directory root) async {
  final archive = Archive();
  void add(String file, Object data) =>
      archive.addFile(ArchiveFile.string(file, jsonEncode(data)));
  add('index.json', {'title': '学校 School', 'revision': '1', 'format': 3});
  add('term_bank_1.json', [
    [
      '先生',
      'せんせい',
      '',
      '',
      0,
      ['teacher'],
      1,
      '',
    ],
    [
      '小学校',
      'しょうがっこう',
      '',
      '',
      0,
      ['primary school'],
      2,
      '',
    ],
  ]);
  add('kanji_bank_1.json', [
    [
      '学',
      'ガク',
      'まな.ぶ',
      '',
      ['study'],
      {},
    ],
  ]);
  final file = File(p.join(root.path, '辞書.zip'));
  await file.writeAsBytes(ZipEncoder().encode(archive));
  final installed = await DictionaryUpdateService.instance.installArchive(
    file.path,
  );
  final directory = await DictionaryStorage.instance.rootDirectory;
  final optional = File(
    p.join(directory.path, installed.name, yomitanKanjiDataFileName),
  );
  if (!await optional.exists()) throw StateError('Kanji data was not imported');
  await optional.writeAsBytes([0xff, 0xfe]);
  await HoshidictsLookupBackend.instance.reloadFromStorage();
  _log('Imported mixed dictionary and damaged only its optional kanji file');
}

Future<void> _lookup(String word, String meaning) async {
  const context = MiningContext(
    mediaType: MiningMediaType.novel,
    sourceLanguage: 'ja',
  );
  final query = '${word}の本';
  final prefetch = DictionaryLookupPopup.prefetch(
    query,
    miningContext: context,
  );
  final results = await prefetch.results;
  if (results.isEmpty ||
      results.first.matched != word ||
      !results.first.term.glossaries.any(
        (entry) => entry.glossary.contains(meaning),
      )) {
    throw StateError('Unexpected lookup for $word');
  }
  var matched = 0;
  final popup = await DictionaryLookupPopup.show(
    context: _library()!,
    anchor: const Rect.fromLTWH(300, 170, 24, 24),
    text: query,
    miningContext: context,
    prefetch: prefetch,
    placement: DictionaryPopupPlacement.leftOrRight,
    onMatchChanged: (length) => matched = length,
  );
  if (popup == null) throw StateError('Missing popup for $word');
  await _until(
    () =>
        matched == word.length &&
        DictionaryLookupPopup.isActive &&
        DictionaryLookupPopup.bounds.value?.isEmpty == false,
    'Popup matched $word ($meaning)',
  );
  popup.dismiss();
  await popup.dismissed;
}
