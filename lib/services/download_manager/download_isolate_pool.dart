import 'dart:collection';
import 'dart:convert';
import 'dart:isolate';
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/page.dart';
import 'package:mangayomi/services/http/m_client.dart';
import 'package:mangayomi/services/http/rhttp/src/model/settings.dart';
import 'package:mangayomi/services/download_manager/download_retry.dart';
import 'package:mangayomi/services/download_manager/m3u8/models/download.dart';
import 'package:mangayomi/services/download_manager/m3u8/models/ts_info.dart';
import 'package:mangayomi/src/rust/frb_generated.dart';
import 'package:mangayomi/utils/downloaded_page_file.dart';
import 'package:mangayomi/utils/extensions/string_extensions.dart';
import 'package:path/path.dart' as path;
import 'package:encrypt/encrypt.dart' as encrypt;

/// Download workers initialize Rust and a network client each. Start them
/// only when a queued download cannot be served by an idle worker.
class DownloadIsolatePool {
  static DownloadIsolatePool? _instance;
  final Set<_PoolWorker> _workers = {};
  final Queue<_PoolWorker> _availableWorkers = Queue();
  final Queue<_DownloadTask> _taskQueue = Queue();
  final Map<String, _PoolWorker> _runningTasks = {};
  final int poolSize;
  final void Function(SendPort)? _testWorkerEntryPoint;
  Future<void>? _initializing;
  int _generation = 0;

  @visibleForTesting
  DownloadIsolatePool.forTesting({
    this.poolSize = 1,
    required void Function(SendPort) workerEntryPoint,
  }) : assert(poolSize > 0),
       _testWorkerEntryPoint = workerEntryPoint;

  DownloadIsolatePool._() : poolSize = 6, _testWorkerEntryPoint = null;

  /// Get the singleton instance of the pool
  static DownloadIsolatePool get instance {
    _instance ??= DownloadIsolatePool._();
    return _instance!;
  }

  /// Exercises the real file/HTTP worker without the optional Rust transport.
  /// Tests run on CI before the native app library is built.
  @visibleForTesting
  static void configureForTesting() {
    _instance?.dispose();
    _instance = DownloadIsolatePool.forTesting(
      workerEntryPoint: _dartHttpWorkerEntryPoint,
    );
  }

  /// Optionally warm the first worker. Concurrent requests share its start.
  Future<void> initialize() =>
      _workers.isEmpty ? _startWorker() : Future<void>.value();

  Future<void> _startWorker() => _initializing ??= _spawnWorker(_generation);

  Future<void> _spawnWorker(int generation) async {
    try {
      final worker = await _PoolWorker.create(
        entryPoint: _testWorkerEntryPoint,
      );
      if (generation != _generation) {
        worker.dispose();
        return;
      }
      _workers.add(worker);
      _availableWorkers.add(worker);
    } catch (error) {
      // A failed replacement must not leave a queued downloader waiting
      // indefinitely. A surviving worker can still drain the queue.
      if (generation == _generation && _workers.isEmpty) {
        _failQueued(
          DownloadPoolException(
            'Download worker failed to start',
            error.toString(),
          ),
        );
      }
      rethrow;
    } finally {
      if (generation == _generation) _initializing = null;
    }
    _processQueue();
  }

  Future<void> submitFileDownload({
    required String taskId,
    required List<PageUrl> pageUrls,
    required int concurrentDownloads,
    required ItemType itemType,
    required void Function(DownloadProgress) onProgress,
    required void Function() onComplete,
    required void Function(Exception) onError,
  }) async {
    final receivePort = ReceivePort();
    final task = _DownloadTask(
      taskId: taskId,
      type: _TaskType.fileDownload,
      params: FileDownloadParams(
        pageUrls: pageUrls,
        concurrentDownloads: concurrentDownloads,
        itemType: itemType,
      ),
      sendPort: receivePort.sendPort,
    );

    // Listen for progress messages
    _listenToTask(receivePort, onProgress, onComplete, onError);
    _enqueueTask(task);
  }

  void _listenToTask(
    ReceivePort receivePort,
    void Function(DownloadProgress) onProgress,
    void Function() onComplete,
    void Function(Exception) onError,
  ) {
    receivePort.listen((message) {
      if (message is DownloadProgress) {
        onProgress(message);
      } else if (message is DownloadComplete || message is Exception) {
        receivePort.close();
        if (message is DownloadComplete) onComplete();
        if (message is Exception) onError(message);
      }
    });
  }

  /// Submit an M3U8 segment download task
  Future<void> submitM3u8Download({
    required String taskId,
    required List<TsInfo> segments,
    required String tempDir,
    required Uint8List? key,
    required Uint8List? iv,
    required int? mediaSequence,
    required int concurrentDownloads,
    required Map<String, String>? headers,
    required ItemType itemType,
    required void Function(DownloadProgress) onProgress,
    required void Function() onComplete,
    required void Function(Exception) onError,
  }) async {
    final receivePort = ReceivePort();
    final task = _DownloadTask(
      taskId: taskId,
      type: _TaskType.m3u8Download,
      params: M3u8DownloadParams(
        segments: segments,
        tempDir: tempDir,
        key: key,
        iv: iv,
        mediaSequence: mediaSequence,
        concurrentDownloads: concurrentDownloads,
        headers: headers,
        itemType: itemType,
      ),
      sendPort: receivePort.sendPort,
    );

    _listenToTask(receivePort, onProgress, onComplete, onError);

    _enqueueTask(task);
  }

  /// Cancel a download task
  void cancelTask(String taskId) {
    final queued = _taskQueue.where((task) => task.taskId == taskId).toList();
    _taskQueue.removeWhere((task) => task.taskId == taskId);
    for (final task in queued) {
      task.sendPort.send(Exception('Download cancelled'));
    }
    _runningTasks[taskId]?.cancelCurrentTask();
  }

  /// Add a task to the queue and try to process it
  void _enqueueTask(_DownloadTask task) {
    _taskQueue.add(task);
    _processQueue();
  }

  void _processQueue() {
    while (_taskQueue.isNotEmpty) {
      if (_availableWorkers.isEmpty &&
          (_workers.length >= poolSize || _initializing != null)) {
        return;
      }
      // A retry can arrive before cancellation finishes. Never give two
      // workers the same chapter's files or overwrite its cancellation handle.
      final task = _taskQueue
          .where((task) => !_runningTasks.containsKey(task.taskId))
          .firstOrNull;
      if (task == null) return;
      if (_availableWorkers.isEmpty) {
        // _spawnWorker reports initialization failures through the task ports.
        _startWorker().ignore();
        return;
      }
      final worker = _availableWorkers.removeFirst();
      if (worker.terminated) {
        _workers.remove(worker);
        continue;
      }
      _taskQueue.remove(task);
      _runningTasks[task.taskId] = worker;
      final generation = _generation;
      unawaited(
        worker.executeTask(task).then((_) {
          if (generation != _generation) return;
          _runningTasks.remove(task.taskId);
          if (worker.terminated) {
            _workers.remove(worker);
          } else {
            _availableWorkers.add(worker);
          }
          _processQueue();
        }),
      );
    }
  }

  void _failQueued(Exception error) {
    while (_taskQueue.isNotEmpty) {
      _taskQueue.removeFirst().sendPort.send(error);
    }
  }

  int get pendingTasks => _taskQueue.length;
  int get activeWorkers => _runningTasks.length;

  @visibleForTesting
  int get workerCount => _workers.length;

  void dispose() {
    _generation++;
    _failQueued(Exception('Download cancelled'));
    for (final worker in _workers) {
      worker.dispose();
    }
    _workers.clear();
    _availableWorkers.clear();
    _initializing = null;
    _runningTasks.clear();
  }
}

/// Supported task types
enum _TaskType { fileDownload, m3u8Download }

/// Download task
class _DownloadTask {
  final String taskId;
  final _TaskType type;
  final dynamic params;
  final SendPort sendPort;

  _DownloadTask({
    required this.taskId,
    required this.type,
    required this.params,
    required this.sendPort,
  });
}

/// Parameters for file download
class FileDownloadParams {
  final List<PageUrl> pageUrls;
  final int concurrentDownloads;
  final ItemType itemType;

  FileDownloadParams({
    required this.pageUrls,
    required this.concurrentDownloads,
    required this.itemType,
  });
}

/// Parameters for M3U8 download
class M3u8DownloadParams {
  final List<TsInfo> segments;
  final String tempDir;
  final Uint8List? key;
  final Uint8List? iv;
  final int? mediaSequence;
  final int concurrentDownloads;
  final Map<String, String>? headers;
  final ItemType itemType;

  M3u8DownloadParams({
    required this.segments,
    required this.tempDir,
    required this.key,
    required this.iv,
    required this.mediaSequence,
    required this.concurrentDownloads,
    required this.headers,
    required this.itemType,
  });
}

/// Pool worker that executes tasks in a persistent Isolate
class _PoolWorker {
  late Isolate _isolate;
  late SendPort _sendPort;
  late ReceivePort _receivePort;
  void Function(Exception)? _cancelCurrent;
  bool terminated = false;

  void cancelCurrentTask() =>
      _cancelCurrent?.call(Exception('Download cancelled'));

  _PoolWorker._();

  static Future<_PoolWorker> create({
    void Function(SendPort)? entryPoint,
  }) async {
    final worker = _PoolWorker._();
    await worker._spawn(entryPoint);
    return worker;
  }

  Future<void> _spawn(void Function(SendPort)? entryPoint) async {
    _receivePort = ReceivePort();

    try {
      _isolate = await Isolate.spawn(
        entryPoint ?? _workerEntryPoint,
        _receivePort.sendPort,
        onError: _receivePort.sendPort,
        onExit: _receivePort.sendPort,
      );
    } catch (_) {
      _receivePort.close();
      rethrow;
    }

    // Wait for the worker to be ready and get its SendPort
    final completer = Completer<SendPort>();
    _receivePort.listen((message) {
      if (message is SendPort) {
        if (!completer.isCompleted) completer.complete(message);
      } else {
        final error = DownloadPoolException(
          'Download worker exited or failed to initialize',
          message,
        );
        if (!completer.isCompleted) {
          completer.completeError(error);
        } else {
          terminated = true;
          _receivePort.close();
          _cancelCurrent?.call(error);
        }
      }
    });

    try {
      _sendPort = await completer.future.timeout(const Duration(seconds: 30));
    } catch (_) {
      _isolate.kill(priority: Isolate.immediate);
      _receivePort.close();
      rethrow;
    }
  }

  /// Execute a task in this worker
  // Workers enter the available queue only after the handshake. Install the
  // cancellation handler synchronously so an immediate cancel cannot miss it.
  Future<void> executeTask(_DownloadTask task) {
    final completer = Completer<void>();

    // Create a port to receive messages from this worker
    final taskPort = ReceivePort();
    _cancelCurrent = (error) {
      // Cancellation must stop disk writes and settle the waiting downloader,
      // otherwise its per-source gate remains held forever.
      _cancelCurrent = null;
      terminated = true;
      _isolate.kill(priority: Isolate.immediate);
      _receivePort.close();
      taskPort.close();
      task.sendPort.send(error);
      if (!completer.isCompleted) completer.complete();
    };

    taskPort.listen((message) {
      // Forward the message to the original task port
      task.sendPort.send(message);

      if (message is DownloadComplete || message is Exception) {
        _cancelCurrent = null;
        taskPort.close();
        completer.complete();
      }
    });

    // Send the task to the worker
    try {
      _sendPort.send(
        _WorkerTask(
          taskId: task.taskId,
          type: task.type,
          params: task.params,
          replyPort: taskPort.sendPort,
        ),
      );
    } catch (error) {
      _cancelCurrent?.call(
        DownloadPoolException('Could not submit download', error.toString()),
      );
    }

    return completer.future;
  }

  void dispose() {
    cancelCurrentTask();
    if (terminated) return;
    terminated = true;
    _isolate.kill(priority: Isolate.immediate);
    _receivePort.close();
  }
}

/// Task sent to the worker
class _WorkerTask {
  final String taskId;
  final _TaskType type;
  final dynamic params;
  final SendPort replyPort;

  _WorkerTask({
    required this.taskId,
    required this.type,
    required this.params,
    required this.replyPort,
  });
}

/// Isolate worker entry point
void _workerEntryPoint(SendPort mainPort) async {
  // Initialize dependencies in the Isolate
  await RustLib.init();

  final httpClient = MClient.httpClient(
    settings: const ClientSettings(
      throwOnStatusCode: false,
      tlsSettings: TlsSettings(verifyCertificates: false),
    ),
  );

  await _runWorker(mainPort, httpClient);
}

void _dartHttpWorkerEntryPoint(SendPort mainPort) async {
  await _runWorker(mainPort, Client());
}

Future<void> _runWorker(SendPort mainPort, Client httpClient) async {
  // Create the receive port for this worker
  final receivePort = ReceivePort();

  // Send the SendPort to the main isolate
  mainPort.send(receivePort.sendPort);

  if (kDebugMode) {
    print('[Download worker] Ready');
  }

  // Listen for tasks
  await for (final message in receivePort) {
    if (message is _WorkerTask) {
      try {
        if (message.type == _TaskType.fileDownload) {
          await _processFileDownload(
            message.params as FileDownloadParams,
            message.replyPort,
            httpClient,
          );
        } else if (message.type == _TaskType.m3u8Download) {
          await processM3u8Download(
            message.params as M3u8DownloadParams,
            message.replyPort,
            httpClient,
          );
        }
      } catch (e) {
        message.replyPort.send(DownloadPoolException('Task failed', e));
      }
    }
  }
}

/// Process a file download
Future<void> _processFileDownload(
  FileDownloadParams params,
  SendPort replyPort,
  Client client,
) async {
  int completed = 0;
  final total = params.pageUrls.length;
  final queue = Queue<PageUrl>.from(params.pageUrls);
  final List<Future<void>> activeTasks = [];

  try {
    while (queue.isNotEmpty || activeTasks.isNotEmpty) {
      while (queue.isNotEmpty &&
          activeTasks.length < params.concurrentDownloads) {
        final pageUrl = queue.removeFirst();
        final task = downloadFile(pageUrl, client, params.itemType, replyPort)
            .then((_) {
              if (params.itemType != ItemType.anime) {
                completed++;
                replyPort.send(
                  DownloadProgress(
                    pageUrl: pageUrl,
                    completed,
                    total,
                    params.itemType,
                  ),
                );
              }
            })
            .catchError((error) {
              replyPort.send(
                DownloadPoolException(
                  'Error downloading ${pageUrl.fileName}',
                  error,
                ),
              );
              throw error;
            });

        activeTasks.add(task);
      }

      if (activeTasks.isNotEmpty) {
        await Future.wait(activeTasks.toList(), eagerError: true);
        activeTasks.clear();
      }
    }

    replyPort.send(DownloadComplete());
  } catch (e) {
    replyPort.send(DownloadPoolException('Download failed', e));
  }
}

/// Download an individual file
@visibleForTesting
Future<void> downloadFile(
  PageUrl pageUrl,
  Client client,
  ItemType itemType,
  SendPort replyPort,
) async {
  try {
    if (itemType != ItemType.anime) {
      final response = await _withRetry(() async {
        final response = await client
            .get(Uri.parse(pageUrl.url), headers: pageUrl.headers)
            .timeout(const Duration(seconds: 30));
        final limited = RateLimitedException.fromResponse(
          response.statusCode,
          response.headers['retry-after'],
        );
        if (limited != null) throw limited;
        if (itemType == ItemType.manga &&
            response.statusCode == HttpStatus.ok) {
          _validateMangaPage(response);
        }
        return response;
      }, 3);
      if (response.statusCode != 200) {
        throw DownloadPoolException(
          'Failed to download file: ${pageUrl.fileName!}',
        );
      }

      final bytes = response.bodyBytes;
      final realExt = detectImageExtension(bytes);
      // fileName has no extension at this point (see download_provider.dart)
      // - the real one is only knowable now that the bytes are in hand.
      final targetFile = File(path.setExtension(pageUrl.fileName!, realExt));
      // Resume and CBZ packing trust the final filename. If a pause kills
      // this worker mid-write, only the temporary file may be left behind.
      final partial = File('${pageUrl.fileName!}.part');
      try {
        await partial.writeAsBytes(bytes);
        await partial.rename(targetFile.path);
      } catch (_) {
        if (await partial.exists()) await partial.delete();
        rethrow;
      }
    } else {
      // Retain bytes between attempts only when the server supplies a validator.
      // If it ignores Range/If-Range, restart instead of appending a full body.
      var offset = 0;
      String? validator;
      await _withRetry(() async {
        var request = Request('GET', Uri.parse(pageUrl.url));
        request.headers.addAll(pageUrl.headers ?? {});
        if (offset > 0 && validator != null) {
          request.headers.removeWhere(
            (key, _) =>
                key.toLowerCase() == 'range' || key.toLowerCase() == 'if-range',
          );
          request.headers['Range'] = 'bytes=$offset-';
          request.headers['If-Range'] = validator!;
        }
        // Connection/response-headers timeout. Without it, a wifi drop after
        // streaming has begun makes the stream idle-timeout fire, retry, and
        // then hang forever on this send with no network — the download stalls
        // with no progress, no retry, and no error. Bail so _withRetry cycles
        // and, once exhausted, the failure propagates to the UI.
        StreamedResponse response = await client
            .send(request)
            .timeout(const Duration(seconds: 30));
        // Accept any 2xx — including 206 Partial Content, which the server
        // returns when the source extension sends `Range: bytes=0-` on the
        // streaming request (e.g. AnimeGG). Rejecting 206 here caused 3
        // retries → silent stall.
        if (response.statusCode < 200 || response.statusCode >= 300) {
          await response.stream.listen((_) {}).cancel();
          final limited = RateLimitedException.fromResponse(
            response.statusCode,
            response.headers['retry-after'],
          );
          if (limited != null) throw limited;
          throw DownloadPoolException(
            'Failed to download file: ${pageUrl.fileName!} '
            '(status ${response.statusCode})',
          );
        }
        final range = RegExp(r'^bytes (\d+)-(\d+)/(\d+)$')
            .firstMatch(response.headers['content-range'] ?? '');
        final append =
            offset > 0 && validator != null && response.statusCode == 206;
        if (response.statusCode == 206 &&
            (range == null ||
                int.parse(range.group(1)!) != (append ? offset : 0))) {
          await response.stream.listen((_) {}).cancel();
          offset = 0;
          validator = null;
          throw DownloadPoolException('Invalid video Content-Range');
        }
        if (!append) offset = 0;
        final etag = response.headers['etag'];
        validator = etag != null && !etag.startsWith('W/')
            ? etag
            : response.headers['last-modified'];
        int total = range != null
            ? int.parse(range.group(3)!)
            : (response.contentLength ?? 0);
        int received = offset;
        // Throttle progress. Emitting on every chunk floods the main isolate
        // with synchronous DB writes (setProgress) and freezes the whole UI
        // while a download runs — worst with large single files (anime .mp4).
        // Send at most once per 1% step (known length) or every 250ms
        // (unknown length); the final 100% is delivered by onComplete.
        int lastPercent = -1;
        final progressWatch = Stopwatch()..start();

        final file = File(pageUrl.fileName!);
        final sink = file.openWrite(
          mode: append ? FileMode.append : FileMode.write,
        );
        try {
          // Idle timeout: if no bytes arrive for 30s the connection has
          // stalled, so fail (and retry) instead of hanging the whole
          // download forever with no progress.
          await for (var value in response.stream.timeout(
            const Duration(seconds: 30),
            onTimeout: (sink) => sink.addError(
              TimeoutException('Download stalled (no data for 30s)'),
            ),
          )) {
            sink.add(value);
            received += value.length;
            final percent = total > 0 ? (received / total * 100).toInt() : -1;
            final shouldSend = percent >= 0
                ? percent != lastPercent
                : progressWatch.elapsedMilliseconds >= 250;
            if (shouldSend) {
              lastPercent = percent;
              if (percent < 0) progressWatch.reset();
              try {
                replyPort.send(
                  DownloadProgress(
                    percent < 0 ? 0 : percent,
                    100,
                    pageUrl: pageUrl,
                    itemType,
                  ),
                );
              } catch (_) {}
            }
          }
          if (received == 0 || (total > 0 && received != total)) {
            throw DownloadPoolException(
              'Incomplete video: received $received of $total bytes',
            );
          }
        } finally {
          await sink.flush();
          await sink.close();
          offset = validator != null ? await file.length() : 0;
        }
        try {
          await validateDownloadedVideoFile(file);
        } catch (_) {
          if (await file.exists()) await file.delete();
          offset = 0;
          validator = null;
          rethrow;
        }
      }, 3);
    }
  } catch (e) {
    throw DownloadPoolException(
      'Failed to process file: ${pageUrl.fileName!}',
      e,
    );
  }
}

final _pageErrorPrefix = RegExp(
  r'^(?:<!doctype|<html\b|<head\b|<body\b|\{|\[)',
  caseSensitive: false,
);

void _validateMangaPage(Response response) {
  final bytes = response.bodyBytes;
  // Content-Length refers to the encoded body when the client decompresses it.
  final encoding = response.headers[HttpHeaders.contentEncodingHeader];
  final expected = int.tryParse(
    response.headers[HttpHeaders.contentLengthHeader] ?? '',
  );
  if ((encoding == null || encoding == 'identity') &&
      expected != null &&
      bytes.length < expected) {
    throw DownloadPoolException('Incomplete manga page');
  }

  // Some sources serve real images with the wrong Content-Type. Check the
  // body for common error documents while preserving unknown image formats.
  final prefix = utf8
      .decode(
        Uint8List.sublistView(bytes, 0, min(bytes.length, 256)),
        allowMalformed: true,
      )
      .trimLeft();
  if (prefix.isEmpty || _pageErrorPrefix.hasMatch(prefix)) {
    throw DownloadPoolException(
      'Expected a manga page, received an empty or error response',
    );
  }
}

/// Process an M3U8 download
Future<void> processM3u8Download(
  M3u8DownloadParams params,
  SendPort replyPort,
  Client client,
) async {
  int completed = 0;
  final total = params.segments.length;
  final queue = Queue<TsInfo>.from(params.segments);
  Object? failure;
  Future<void> worker() async {
    while (queue.isNotEmpty && failure == null) {
      final segment = queue.removeFirst();
      try {
        await _downloadSegment(segment, params, client);
        completed++;
        replyPort.send(
          DownloadProgress(completed, total, params.itemType, segment: segment),
        );
      } catch (error) {
        failure ??= error;
      }
    }
  }

  // Refill each slot immediately; a slow segment must not hold up a batch.
  // Settle all writers before reporting failure or reusing this worker.
  await Future.wait(
    List.generate(params.concurrentDownloads.clamp(1, 8), (_) => worker()),
  );
  if (failure != null) {
    replyPort.send(DownloadPoolException('M3U8 download failed', failure));
  } else {
    replyPort.send(DownloadComplete());
  }
}

/// Download a TS segment
Future<void> _downloadSegment(
  TsInfo ts,
  M3u8DownloadParams params,
  Client client,
) async {
  final file = File(path.join(params.tempDir, '${ts.name}.ts'));
  final partial = File('${file.path}.part');
  try {
    await _withRetry(() async {
      try {
        final request = Request('GET', Uri.parse(ts.url));
        request.headers.addAll(params.headers ?? {});
        if (!request.headers.keys.any(
          (name) => name.toLowerCase() == HttpHeaders.rangeHeader,
        )) {
          request.headers[HttpHeaders.rangeHeader] = 'bytes=0-';
        }
        final response = await client
            .send(request)
            .timeout(const Duration(seconds: 30));
        if (response.statusCode != 200 && response.statusCode != 206) {
          await response.stream.listen((_) {}).cancel();
          final limited = RateLimitedException.fromResponse(
            response.statusCode,
            response.headers['retry-after'],
          );
          if (limited != null) throw limited;
          throw DownloadPoolException(
            'Failed to download segment: ${ts.name} (status ${response.statusCode})',
          );
        }
        final sink = partial.openWrite();
        try {
          await sink.addStream(
            response.stream.timeout(const Duration(seconds: 30)),
          );
          await sink.flush();
        } finally {
          await sink.close();
        }
        final length = await partial.length();
        if (length == 0 ||
            (response.contentLength != null &&
                length != response.contentLength)) {
          throw DownloadPoolException('Incomplete segment: ${ts.name}');
        }
        if (params.key != null) {
          final bytes = await partial.readAsBytes();
          final index = int.parse(ts.name.substringAfter('TS_'));
          final decrypted = _aesDecrypt(
            (params.mediaSequence ?? 0) + index - 1,
            bytes,
            params.key!,
            iv: params.iv,
          );
          await partial.writeAsBytes(decrypted);
        }
        final contentType =
            response.headers[HttpHeaders.contentTypeHeader] ?? '';
        if (isLikelyMpegTs(ts.url, contentType) ||
            contentType.toLowerCase().startsWith('image/') ||
            contentType.toLowerCase().contains('text/html')) {
          final normalized = normalizeMpegTsSegment(
            await partial.readAsBytes(),
          );
          await partial.writeAsBytes(normalized, flush: true);
        }
        // Only complete, decrypted segments may be reused after a retry.
        await partial.rename(file.path);
      } catch (_) {
        if (await partial.exists()) await partial.delete();
        rethrow;
      }
    }, 3);
  } catch (e) {
    throw DownloadPoolException('Failed to process segment: ${ts.name}', e);
  }
}

const _mpegTsPacketSize = 188;
const _minimumMpegTsSyncRun = 4;
const _maxMpegTsPrefix = 8 * 1024;

bool isLikelyMpegTs(String url, String contentType) {
  final urlPath = Uri.tryParse(url)?.path.toLowerCase() ?? url.toLowerCase();
  return urlPath.endsWith('.ts') || contentType.toLowerCase().contains('mp2t');
}

bool hasErrorMediaPrefix(List<int> bytes) {
  bool startsWith(List<int> signature) =>
      bytes.length >= signature.length &&
      List.generate(
        signature.length,
        (index) => bytes[index] == signature[index],
      ).every((matches) => matches);
  final textPrefix = String.fromCharCodes(bytes.take(256)).trimLeft();
  return startsWith([0x89, 0x50, 0x4e, 0x47]) ||
      startsWith([0xff, 0xd8, 0xff]) ||
      startsWith([0x47, 0x49, 0x46, 0x38]) ||
      RegExp(r'^(<!doctype|<html)', caseSensitive: false).hasMatch(textPrefix);
}

/// Removes CDN error-image/junk prefixes and returns a stable MPEG-TS grid.
/// Throws for image/HTML/error bodies so they are retried instead of merged.
Uint8List normalizeMpegTsSegment(List<int> bytes) {
  if (bytes.length < _mpegTsPacketSize * _minimumMpegTsSyncRun) {
    throw DownloadPoolException('Transport stream segment is too small');
  }
  final lastCandidate =
      (bytes.length - (_mpegTsPacketSize * _minimumMpegTsSyncRun)).clamp(
        0,
        _maxMpegTsPrefix,
      );
  int start = -1;
  for (var candidate = 0; candidate <= lastCandidate; candidate++) {
    var aligned = true;
    for (var packet = 0; packet < _minimumMpegTsSyncRun; packet++) {
      if (bytes[candidate + packet * _mpegTsPacketSize] != 0x47) {
        aligned = false;
        break;
      }
    }
    if (aligned) {
      start = candidate;
      break;
    }
  }
  if (start < 0) {
    throw DownloadPoolException('Response is not an MPEG-TS segment');
  }
  final completeLength =
      ((bytes.length - start) ~/ _mpegTsPacketSize) * _mpegTsPacketSize;
  if (completeLength < _mpegTsPacketSize * _minimumMpegTsSyncRun) {
    throw DownloadPoolException('Transport stream segment is incomplete');
  }
  if (start == 0 && completeLength == bytes.length && bytes is Uint8List) {
    return bytes;
  }
  return Uint8List.fromList(bytes.sublist(start, start + completeLength));
}

/// Rejects the common false-success responses before an anime download is
/// recorded as complete. Unknown large containers remain supported.
Future<void> validateDownloadedVideoFile(File file) async {
  if (!await file.exists()) {
    throw DownloadPoolException('Downloaded video file is missing');
  }
  if (await file.length() < 64 * 1024) {
    throw DownloadPoolException('Downloaded video file is too small');
  }
  final handle = await file.open();
  late final Uint8List prefix;
  try {
    prefix = await handle.read(8 * 1024);
  } finally {
    await handle.close();
  }
  if (hasErrorMediaPrefix(prefix)) {
    throw DownloadPoolException(
      'Downloaded video contains an image or HTTP error response',
    );
  }
}

/// AES decryption
Uint8List _aesDecrypt(
  int sequence,
  Uint8List encrypted,
  Uint8List key, {
  Uint8List? iv,
}) {
  try {
    if (iv == null) {
      iv = Uint8List(16);
      ByteData.view(iv.buffer).setUint64(8, sequence);
    }
    final encrypter = encrypt.Encrypter(
      encrypt.AES(encrypt.Key(key), mode: encrypt.AESMode.cbc),
    );
    return Uint8List.fromList(
      encrypter.decryptBytes(encrypt.Encrypted(encrypted), iv: encrypt.IV(iv)),
    );
  } catch (e) {
    throw DownloadPoolException('Decryption failed', e);
  }
}

/// Helper for retry
/// Runs [operation] until it succeeds, waiting longer after each failure.
///
/// The attempts used to follow each other at once, so a server answering
/// 429 got all three within a second and the download failed (#1087). A
/// server asking to slow down gets [rateLimitedAttempts] and the wait it
/// asked for.
Future<T> _withRetry<T>(Future<T> Function() operation, int maxRetries) async {
  int attempts = 0;
  while (true) {
    try {
      attempts++;
      return await operation();
    } catch (e) {
      final limited = e is RateLimitedException ? e : null;
      final allowed = limited != null
          ? max(maxRetries, rateLimitedAttempts)
          : maxRetries;
      if (attempts >= allowed) {
        throw DownloadPoolException(
          'Operation failed after $attempts attempts',
          e,
        );
      }
      await Future.delayed(
        retryDelay(attempts, retryAfter: limited?.retryAfter),
      );
    }
  }
}

/// Pool exception
class DownloadPoolException implements Exception {
  final String message;
  final dynamic originalError;

  DownloadPoolException(this.message, [this.originalError]);

  @override
  String toString() =>
      'DownloadPoolException: $message${originalError != null ? ' ($originalError)' : ''}';
}
