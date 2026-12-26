import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mangayomi/eval/interface.dart';
import 'package:mangayomi/eval/lib.dart';
import 'package:mangayomi/eval/lnreader/http.dart';
import 'package:mangayomi/eval/lnreader/service.dart';
import 'package:mangayomi/repositories/db.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/services/http/m_client.dart';
import 'package:mangayomi/utils/log/log.dart';

class _IsolateData {
  final SendPort sendPort;
  final RootIsolateToken rootIsolateToken;
  final String databaseDirectory;

  _IsolateData({
    required this.sendPort,
    required this.rootIsolateToken,
    required this.databaseDirectory,
  });
}

class _IsolateWorker {
  Isolate? isolate;
  ReceivePort? receivePort;
  StreamSubscription? receiveSub;
  SendPort? sendPort;
  bool isBusy = false;

  Future<void> start(RootIsolateToken rootToken) async {
    receivePort = ReceivePort();
    isolate = await Isolate.spawn(
      GetIsolateService._getIsolateServiceEntryPoint,
      _IsolateData(
        sendPort: receivePort!.sendPort,
        rootIsolateToken: rootToken,
        databaseDirectory: isar.directory!,
      ),
    );

    final completer = Completer<SendPort>();
    receiveSub = receivePort!.listen((message) {
      if (message is SendPort) {
        completer.complete(message);
      }
      if (message is String) {
        final logged = redactHeadersInText(message);
        if (logged.startsWith('LoggerLevel.warning:')) {
          Logger.add(
            LoggerLevel.warning,
            logged.replaceFirst('LoggerLevel.warning:', ''),
          );
        } else {
          Logger.add(LoggerLevel.info, logged);
        }
        if (kDebugMode) {
          print(message.replaceFirst('LoggerLevel.warning:', ''));
        }
      }
    });

    sendPort = await completer.future.timeout(
      const Duration(seconds: 5),
      onTimeout: () => throw StateError('Isolate handshake timed out'),
    );
  }

  Future<void> stop() async {
    sendPort?.send('dispose');
    isolate?.kill(priority: Isolate.immediate);
    await receiveSub?.cancel();
    receivePort?.close();
  }
}

class GetIsolateService {
  bool _isRunning = false;
  final List<_IsolateWorker> _workers = [];
  final List<Completer<_IsolateWorker>> _pendingWorkers = [];
  static const int _poolSize = 4;

  Future<void>? _starting;

  Future<void> start() {
    if (_isRunning) return Future.value();
    return _starting ??= _startWorkers().whenComplete(() => _starting = null);
  }

  Future<void> _startWorkers() async {
    try {
      final rootToken = RootIsolateToken.instance!;
      for (int i = 0; i < _poolSize; i++) {
        final worker = _IsolateWorker();
        _workers.add(worker);
        await worker.start(rootToken);
      }
      _isRunning = true;
    } catch (_) {
      // Startup is also requested speculatively after launch. Clean up a
      // partial pool so a later browse can retry without leaking workers.
      await stop();
    }
  }

  static Future<dynamic> _invoke(
    ExtensionService service,
    String? method, {
    String? url,
    int? page,
    String? query,
    List<dynamic>? filters,
  }) async {
    switch (method) {
      case 'getDetail':
        return service.getDetail(url!);
      case 'getEpubDownload' when service is LNReaderExtensionService:
        return service.getEpubDownload(url!);
      case 'getPopular':
        return service.getPopular(page!);
      case 'getLatestUpdates':
        return service.getLatestUpdates(page!);
      case 'search':
        return service.search(query!, page!, filters!);
      case 'getVideoList':
        return service.getVideoList(url!);
      case 'getPageList':
        return service.getPageList(url!);
      case 'getHtmlContent':
        return service.getHtmlContent(query ?? '', url!);
      case 'getHeaders':
        return service.getHeaders();
      default:
        throw ArgumentError('Unknown service type: $method');
    }
  }

  static Future<void> _getIsolateServiceEntryPoint(
    _IsolateData isolateData,
  ) async {
    BackgroundIsolateBinaryMessenger.ensureInitialized(
      isolateData.rootIsolateToken,
    );

    await initializeDateFormatting();

    // The main isolate already selected the directory and ran migrations.
    // Repeating them here can mark an already refreshed tracker as pending.
    isar = await StorageProvider().openDatabase(
      isolateData.databaseDirectory,
      inspector: kDebugMode,
    );

    final receivePort = ReceivePort();
    Zone.current
        .fork(
          specification: ZoneSpecification(
            print: (self, parent, zone, line) {
              isolateData.sendPort.send(line);
            },
          ),
        )
        .run(() async {
          isolateData.sendPort.send(receivePort.sendPort);
          receivePort.listen((message) async {
            if (message is Map<String, dynamic>) {
              final responsePort = message['responsePort'] as SendPort;
              try {
                final url = message['url'] as String?;
                final page = message['page'] as int?;
                final query = message['query'] as String?;
                final filterList = message['filterList'] as List?;
                final source = message['source'] as Source?;
                final serviceType = message['serviceType'] as String?;
                final useLoggerValue = message['useLogger'] as bool?;
                cfPort = message['cfPort'] as int;
                webviewBridgeToken =
                    message['webviewBridgeToken'] as String? ?? '';
                if (useLoggerValue != null) {
                  useLogger = useLoggerValue;
                }
                final service = LNReaderExtensionService(
                  source!,
                  htmlLibrary: message['htmlLibrary'] as String?,
                );
                try {
                  final result = await _invoke(
                    service,
                    serviceType,
                    url: url,
                    page: page,
                    query: query,
                    filters: filterList,
                  );
                  responsePort.send({'success': true, 'data': result});
                } finally {
                  service.dispose();
                }
              } catch (e) {
                responsePort.send({
                  'success': false,
                  'error': e is LNReaderHttpException ? e : e.toString(),
                });
              } finally {
                useLogger = false;
              }
            } else if (message == 'dispose') {
              receivePort.close();
            }
          });
        });
  }

  Future<_IsolateWorker> _getAvailableWorker() async {
    if (!_isRunning) {
      throw Exception('Isolate service not running');
    }
    for (final worker in _workers) {
      if (!worker.isBusy) {
        worker.isBusy = true;
        return worker;
      }
    }
    final completer = Completer<_IsolateWorker>();
    _pendingWorkers.add(completer);
    return completer.future.timeout(
      const Duration(seconds: 40),
      onTimeout: () {
        _pendingWorkers.remove(completer);
        throw TimeoutException('Timed out waiting for an LNReader worker');
      },
    );
  }

  void _releaseWorker(_IsolateWorker worker) {
    worker.isBusy = false;
    if (_pendingWorkers.isNotEmpty) {
      final next = _pendingWorkers.removeAt(0);
      worker.isBusy = true;
      next.complete(worker);
    }
  }

  Future<T> get<T>({
    String? url,
    int? page,
    String? query,
    List<dynamic>? filterList,
    Source? source,
    String? serviceType,
    String? proxyServer,
    bool? autoUpdateExtensions,
    String? androidProxyServer,
    bool? useLogger,
  }) async {
    if (source?.sourceCodeLanguage != SourceCodeLanguage.lnreader) {
      return withExtensionService(source!, proxyServer ?? '', (service) async {
        return await _invoke(
          service,
          serviceType,
          url: url,
          page: page,
          query: query,
          filters: filterList,
        ) as T;
      });
    }
    await start();
    final html = serviceType == 'getHeaders'
        ? null
        : await LNReaderExtensionService.loadHtmlLibrary();
    final worker = await _getAvailableWorker();
    final responsePort = ReceivePort();
    try {
      worker.sendPort!.send({
        'url': ?url,
        'page': ?page,
        'query': ?query,
        'filterList': ?filterList,
        'serviceType': ?serviceType,
        'source': source,
        'htmlLibrary': ?html,
        'responsePort': responsePort.sendPort,
        'useLogger': ?useLogger,
        'cfPort': cfPort,
        'webviewBridgeToken': webviewBridgeToken,
      });
      // Await and decode in the caller's future. A cast failure in a port
      // listener used to cancel the timer and leave its completer pending.
      final response = await responsePort.first.timeout(
        const Duration(seconds: 40),
      );
      if (response is! Map) throw StateError('Invalid LNReader response');
      if (response['success'] != true) {
        final error = response['error'];
        if (error is LNReaderHttpException) throw error;
        throw Exception(error);
      }
      return response['data'] as T;
    } finally {
      responsePort.close();
      _releaseWorker(worker);
    }
  }

  Future<void> stop() async {
    for (final worker in _workers) {
      await worker.stop();
    }
    _workers.clear();
    for (final pending in _pendingWorkers) {
      if (!pending.isCompleted) {
        pending.completeError(StateError('Isolate service stopped'));
      }
    }
    _pendingWorkers.clear();
    _isRunning = false;
  }
}

final getIsolateService = GetIsolateService();
