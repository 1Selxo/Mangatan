import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/main.dart' as app;
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/source.dart' show SourceSchema;
import 'package:mangayomi/modules/more/settings/browse/extension_server/extension_server_release.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/providers/browse_state_provider.dart';
import 'package:mangayomi/services/m_extension_server.dart';
import 'package:path/path.dart' as path;

import '../test_utils/isar_library.dart';

class _LoopbackServer extends AndroidProxyServerState {
  @override
  String build() => 'http://127.0.0.1:8080';

  @override
  void set(String value) {
    state = value;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('does not adopt or stop another program on the default port', () async {
    final container = ProviderContainer(
      overrides: [
        androidProxyServerStateProvider.overrideWith(_LoopbackServer.new),
      ],
    );
    addTearDown(container.dispose);
    final caller = Provider(MExtensionServerPlatform.fromRef);
    final bridge = container.read(caller);
    final requests = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const plugin = MethodChannel('m_extension_server');
    messenger.setMockMethodCallHandler(plugin, (_) async => 'OK');
    addTearDown(() => messenger.setMockMethodCallHandler(plugin, null));

    var body = 'Unrelated local application';
    await http.runWithClient(
      () async {
        expect(await bridge.check(), isFalse);
        expect(requests, ['/', '/capabilities']);
        body = 'mextensionserver Server Running';
        expect(await bridge.check(), isTrue);
        body = 'Unrelated local application';
        await bridge.stopServer();
        expect(requests, isNot(contains('/stop')));
      },
      () => MockClient((request) async {
        requests.add(request.url.path);
        return http.Response(body, 200);
      }),
    );
  }, skip: Abi.current() != Abi.linuxX64);

  test(
    'quitting leaves an external proxy intact until switching to local files',
    () async {
      final container = ProviderContainer(
        overrides: [
          androidProxyServerStateProvider.overrideWith(_LoopbackServer.new),
        ],
      );
      addTearDown(container.dispose);
      const external = 'http://bridge.example.test:8080';
      container.read(androidProxyServerStateProvider.notifier).set(external);
      final bridge = container.read(Provider(MExtensionServerPlatform.fromRef));
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const plugin = MethodChannel('m_extension_server');
      messenger.setMockMethodCallHandler(plugin, (_) async => 'OK');
      addTearDown(() => messenger.setMockMethodCallHandler(plugin, null));
      final requests = <String>[];
      await http.runWithClient(
        () async {
          await bridge.startServer();
          expect(bridge.baseUrl, external);
          await bridge.stopServer();
          expect(bridge.baseUrl, external);
          await bridge.stopServer(switchToLocal: true);
          expect(bridge.hasBridgeAddress, isFalse);
          expect(requests, ['/']);
        },
        () => MockClient((request) async {
          requests.add(request.url.path);
          return http.Response('unavailable', 503);
        }),
      );
    },
    skip: Abi.current() != Abi.linuxX64,
  );

  test(
    'a slow update does not hold up startup or race an explicit update',
    () async {
      final temp = await Directory.systemTemp.createTemp('bridge-start-');
      addTearDown(() => temp.delete(recursive: true));
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const documents = MethodChannel('plugins.flutter.io/path_provider');
      const plugin = MethodChannel('m_extension_server');
      messenger.setMockMethodCallHandler(documents, (_) async => temp.path);
      final launched = <String>[];
      final stopping = Completer<void>();
      final stopped = Completer<void>();
      messenger.setMockMethodCallHandler(plugin, (call) async {
        if (call.method == 'startServer') {
          launched.add(call.arguments['serverJarPath'] as String);
        } else if (call.method == 'stopServer') {
          stopping.complete();
          await stopped.future;
        }
        return 'OK';
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(documents, null);
        messenger.setMockMethodCallHandler(plugin, null);
      });
      final root = await StorageProvider().getExtensionServerDirectory();
      expect(path.isWithin(temp.path, root.path), isTrue);
      final java = File(path.join(root.path, 'java'))..createSync();
      final jar = File(path.join(root.path, 'MExtensionServer-v1.0.jar'))
        ..createSync();
      await Isar.initializeIsarCore(
        libraries: {Abi.current(): await isarTestLibraryPath()},
      );
      app.isar = await Isar.open([
        SettingsSchema,
        SourceSchema,
      ], directory: temp.path);
      addTearDown(() => app.isar.close(deleteFromDisk: true));
      app.isar.writeTxnSync(() {
        app.isar.settings.putSync(
          Settings()
            ..androidProxyServer = 'http://127.0.0.1:0'
            ..jrePath = java.path
            ..extensionServerPath = jar.path,
        );
      });
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final caller = Provider(MExtensionServerPlatform.fromRef);
      final bridge = container.read(caller);
      final progress = MExtensionServerPlatform.setupProgress;
      final archive = Archive()
        ..addFile(ArchiveFile.string('MExtensionServer-v2.0.jar', 'jar'))
        ..addFile(ArchiveFile.string('jre/jre/release', 'JAVA_VERSION="21"'))
        ..addFile(
          ArchiveFile.string(
            'jre/jre/bin/java',
            // A second process just to read the version would fail the
            // compatibility check. The bundled metadata is sufficient.
            '#!/bin/sh\necho \'openjdk version "17"\'',
          ),
        );
      final bytes = ZipEncoder().encode(archive);
      const asset = 'linux-x64-bundle.zip';
      final release = ExtensionServerRelease(
        version: '2.0',
        assetName: asset,
        url: Uri.parse(
          'https://github.com/1Selxo/M-Extension-Server/releases/download/v2.0/$asset',
        ),
        size: bytes.length,
        digest: 'sha256:${sha256.convert(bytes)}',
      );
      final automatic = Completer<void>();
      final manual = Completer<void>();
      final downloading = Completer<void>();
      final installing = Completer<void>();
      final probes = <String>[];
      final checking = Completer<void>();
      final checked = Completer<void>();

      Stream<List<int>> stallDownload() async* {
        // Deliver enough bytes to trigger onProgress, then keep the download
        // open until after the user starts a manual update.
        yield bytes;
        downloading.complete();
        await automatic.future;
        throw const SocketException('Download canceled');
      }

      Future<http.StreamedResponse> respond(
        http.BaseRequest request,
        Stream<List<int>> _,
      ) async {
        http.StreamedResponse ok(String text) =>
            http.StreamedResponse(Stream.value(utf8.encode(text)), 200);
        if (request.url.host == '127.0.0.1') {
          probes.add(request.url.path);
          if (request.url.path == '/capabilities' &&
              downloading.isCompleted &&
              !checking.isCompleted) {
            checking.complete();
            await checked.future;
          }
          return ok(
            '{"mangatanMihonBridge":1,"sourceFactory":true,"preferenceCallbacks":true}',
          );
        }
        if (request.url.host == 'api.github.com') {
          return ok(
            jsonEncode([
              {
                'tag_name': 'v2.0',
                'assets': [
                  {
                    'name': asset,
                    'size': bytes.length,
                    'digest': release.digest,
                    'browser_download_url': release.url.toString(),
                  },
                ],
              },
            ]),
          );
        }
        if (!downloading.isCompleted) {
          return http.StreamedResponse(stallDownload(), 200);
        }
        installing.complete();
        await manual.future;
        return http.StreamedResponse(Stream.value(bytes), 200);
      }

      await http.runWithClient(() async {
        expect(bridge.hasBridgeAddress, isFalse);
        final boot = bridge.startServer();
        // Source screens may close while the process-wide launch continues.
        container.invalidate(caller);
        await boot.timeout(const Duration(seconds: 5));
        await downloading.future;
        expect(bridge.hasBridgeAddress, isTrue);
        expect(launched, [jar.path]);
        expect(progress.value, isNull);
        probes.clear();
        final inFlight = bridge.startForegroundServer();
        await checking.future;
        expect(probes, ['/capabilities']);
        final replacement = bridge.startServer(
          install: (root: root, release: release),
        );
        checked.complete();
        await inFlight;
        await stopping.future;
        expect(bridge.startServer(), same(replacement));
        stopped.complete();
        await installing.future;
        expect(bridge.hasBridgeAddress, isFalse);
        // The canceled check completes while the explicit update is active.
        automatic.complete();
        await Future<void>.delayed(Duration.zero);
        expect(progress.value, isNotNull);
        manual.complete();
        await replacement;
        expect(bridge.hasBridgeAddress, isTrue);
        expect(progress.value, isNull);
        expect(launched, [jar.path, endsWith('MExtensionServer-v2.0.jar')]);
        expect(
          app.isar.settings.getSync(227)!.extensionServerPath,
          launched.last,
        );
      }, () => MockClient.streaming(respond));
    },
    // Linux launches via the platform channel while Windows starts java.exe.
    skip: Abi.current() != Abi.linuxX64,
  );
}
